# Lab 5 - Server-Side File Registry with Client Tracking

- **Author:** Elijah Heimsoth
- **Course:** Network Programming 3762
- **Date:** 04-10-2026

## Overview

This lab expands the UDP multicast server from Lab 4 to handle **multiple clients registering files**, with the server maintaining a **linked-list-based data structure** (`FileInfo`) that tracks which clients possess each file based on unique SHA-256 file hashes.

The client reads all files from a user-specified directory, splits each file into 500 KB chunks, computes SHA256 hashes for each chunk and the full file, stores the chunks to disk, and sends the file metadata as serialized JSON to a multicast group over UDP.

The server joins the multicast group, receives the serialized JSON strings, deserializes them with cJSON, and **registers each file** in a `FileInfo` linked list. When multiple clients send the same file (identified by matching `fullFileHash`), the server appends the new client's IP and port to the existing entry rather than creating a duplicate. After each registration, the server displays the full file registry showing all files and their associated peers. Multiple servers can join the same multicast group to receive messages simultaneously.

## Building

### Linux

```bash
make            # Build both client and server
make client     # Build only the client
make server     # Build only the server
make clean      # Remove compiled binaries
```

### macOS (Homebrew OpenSSL)

```bash
make -f makefile-mac            # Build both client and server
make client -f makefile-mac     # Build only the client
make server -f makefile-mac     # Build only the server
make clean -f makefile-mac      # Remove compiled binaries
```

Compiled with `gcc -g -Wall` for debug symbols and all warnings enabled. The client links against OpenSSL (`-lssl -lcrypto`) for SHA256 hashing. The server does not require OpenSSL.

## Running

### 1. Start the server(s)

```bash
./server <multicast_ip> <port>
```

Example:

```bash
./server 239.0.0.1 5000
```

- `multicast_ip` must be in the multicast range: 224.0.0.0-239.255.255.255
- `port` must be between 0 and 65535

The server joins the specified multicast group, then runs continuously until interrupted with Ctrl+C. Multiple servers can join the same group to receive messages simultaneously. Each server independently maintains its own file registry.

### 2. Start the client(s)

```bash
./client <multicast_ip> <port> <directory_path>
```

Example:

```bash
./client 239.0.0.1 5000 ./input/AllFiles
```

- `multicast_ip` must be in the multicast range: 224.0.0.0-239.255.255.255
- `port` must be between 0 and 65535
- `directory_path` must be an existing directory containing files to process

The client creates a `CHUNKS` subdirectory inside the provided directory (if it does not already exist), processes all regular files, sends the JSON metadata to the multicast group, and outputs the formatted JSON to stdout.

## JSON Structure

The JSON data sent from the client contains the following fields for each file:

```json
{
    "fileName": "IstanbulStreet.jpeg",
    "fileSize": 2926071,
    "numberOfChunks": 6,
    "chunk_hashes": [
        "bebd0ecde7f12b83868c8b27c33c5bf3143d416b604e723da36a05600d60380b",
        "c7de16a35c39d72996de0c5a5635e40f482c90ff4840222fb4ec7283039a2705",
        "68afaefc4c1ecd59661e9d60632ca4f5b5171b52e998232aa8af7becb21543ee",
        "ea8516e6da94bdbcd39829e1b0f88ac48a6157b18d24f722238e71647ffe63d3",
        "1827f2e214540bbc5ac5c77945253d4235e397efcfe7796e20ee79be85068592",
        "762cc2436e96df53f9ff875a648d02d94da384633c2c0f3746528fe1426b9464"
    ],
    "fullFileHash": "dcd49bdac16c1eee2dfdf340067741f5256d8e15d5b26963ac3277358930c75e"
}
```

The server uses `fileName` and `fullFileHash` for registration. The `fullFileHash` serves as the unique identifier, and two files with the same hash are considered the same file, regardless of filename.

## Example Output

### Client

```
========================SETUP========================
Socket created, destination set to 239.0.0.1:5000
Directory: ./input/OneFile
CHUNKS directory: ./input/OneFile/CHUNKS
=====================================================

Processing: Agora.jpeg (2585827 bytes)
Sent to 239.0.0.1:5000:
=====================================================
{
        "fileName":     "Agora.jpeg",
        "fileSize":     2585827,
        "numberOfChunks":       6,
        "chunk_hashes": ["a1b2c3d4...", "e5f6a7b8...", ...],
        "fullFileHash": "e5f6a7b8c9d0..."
}
=====================================================

All files processed and sent.
```

### Server

After receiving files from two clients:

```
========================SETUP========================
Socket created, joined multicast group 239.0.0.1 on port 5000...
=====================================================
Listening for incoming JSON data...

Received from 192.168.1.100:58762
=====================================================
{
        "fileName":     "Agora.jpeg",
        "fileSize":     2585827,
        "numberOfChunks":       6,
        "chunk_hashes": ["a1b2c3d4...", "e5f6a7b8...", ...],
        "fullFileHash": "e5f6a7b8c9d0..."
}
  -> Registering new file 'Agora.jpeg' from 192.168.1.100:58762

Received from 192.168.1.101:49301
=====================================================
{
        "fileName":     "Agora.jpeg",
        "fileSize":     2585827,
        "numberOfChunks":       6,
        "chunk_hashes": ["a1b2c3d4...", "e5f6a7b8...", ...],
        "fullFileHash": "e5f6a7b8c9d0..."
}
  -> File 'Agora.jpeg' already in registry, adding peer 192.168.1.101:49301

================== FILE REGISTRY ==================
File: Agora.jpeg
Hash: e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6
Peers (2):
  1. 192.168.1.100:58762
  2. 192.168.1.101:49301
====================================================
```

The file registry section at the bottom refreshes in-place after each received datagram using ANSI escape sequences, so only the most current registry state is visible.

## Design

### Client (`client.c`)

The client orchestrates file processing and network transmission. Reused from Lab 4 without modification.


| Function | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `main()` | Validates arguments via `validateArguments()`, creates the UDP socket via `setupSocket()`, creates the `CHUNKS` subdirectory with `mkdir()`, then iterates the directory with `opendir()`/`readdir()`. For each regular file, calls `processFile()` to chunk, hash, and store the file. Serializes each file's JSON metadata with `cJSON_PrintUnformatted()` and sends it individually to the multicast group via `sendto()`. Prints formatted output and sleeps 500ms between sends. |


### Server (`server.c`)

The server receives JSON file metadata and registers files in a linked list.


| Function               | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ---------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `main()`               | Validates arguments via `validateArguments()`, creates and binds the UDP socket using `setupSocket()`, joins the multicast group via `joinMulticastGroup()`, then enters an infinite receive loop calling `recvfrom()`. For each received datagram, null-terminates the buffer, parses the JSON string with `cJSON_Parse()`, detects whether the root element is an array or object, prints the formatted JSON, and calls `handleFileObject()` to register each file. After registration, calls `printFileList()` to display the current file registry. Uses ANSI escape sequences to refresh only the registry section in-place. |
| `joinMulticastGroup()` | Populates an `ip_mreq` struct with the multicast group address and `INADDR_ANY` for the local interface, then calls `setsockopt()` with `IP_ADD_MEMBERSHIP` to subscribe the socket to the multicast group. Returns 0 on success, -1 on error.                                                                                                                                                                                                                                                                                                                                                                                    |
| `handleFileObject()`   | Helper that calls `registerFile()` for a single parsed cJSON file object and reports warnings on failure. Bridges the server's receive loop with the file registry module.                                                                                                                                                                                                                                                                                                                                                                                                                                                        |


### File Registry (`file_registry.c`)

The file registry module implements the linked-list-based `FileInfo` data structure for tracking file registrations from multiple clients.


| Function               | Purpose                                                                                                                                                                                                                                                                                                                                                              |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `findFileByHash()`     | Traverses the linked list comparing each node's `fullFileHash` against a target hash using `strcmp()`. Returns a pointer to the matching `FileInfo` node, or NULL if no match is found.                                                                                                                                                                              |
| `isClientRegistered()` | Iterates through a `FileInfo` node's `clientIP` and `clientPort` arrays to check whether a client (identified by both IP and port) is already registered. Returns 1 if duplicate, 0 otherwise.                                                                                                                                                                       |
| `addPeerToFile()`      | Appends a client's IP and port to an existing `FileInfo` node's parallel arrays. First checks for duplicates via `isClientRegistered()` and verifies the peer count has not reached `MAXPEERS`. Increments `numberOfPeers` on success. Returns 0 on success, -1 if duplicate or at capacity.                                                                         |
| `createFileInfo()`     | Allocates a new `FileInfo` node with `malloc()`, zeroes the memory with `memset()`, copies the filename and hash with `strncpy()`, registers the first client via `addPeerToFile()`, and returns the new node. Returns NULL on allocation failure.                                                                                                                   |
| `registerFile()`       | Orchestrator function: extracts `fileName` and `fullFileHash` from the parsed cJSON object using `cJSON_GetObjectItem()` and `cJSON_GetStringValue()`, calls `findFileByHash()` to search for an existing entry, then either calls `addPeerToFile()` (existing file) or `createFileInfo()` followed by head insertion (new file). Returns 0 on success, -1 on error. |
| `printFileList()`      | Traverses the linked list and prints each file's name, SHA-256 hash, peer count, and all registered client IP:port pairs. Returns the number of terminal lines printed, which the server uses to erase and refresh only the registry section on the next datagram.                                                                                                   |


### File Processing (`file_processing.c`)

The file processing module contains the core chunking and hashing logic. Reused from Lab 4 without modification.


| Function          | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `processFile()`   | Opens a file in binary mode, gets its size via `fstat()`, and initializes a full-file SHA256 context. Reads the file in 500 KB chunks in a loop: each chunk's bytes are fed to both the full-file SHA256 context and a per-chunk SHA256 computation via `computeSHA256()`. Each chunk is written to the `CHUNKS` directory using its hash as the filename. After all chunks are read, finalizes the full-file hash and returns a cJSON object with the file's metadata. |
| `computeSHA256()` | Wrapper around the OpenSSL EVP API that performs a complete SHA256 hash of a single buffer. Creates a digest context, initializes for SHA-256, feeds the data, finalizes, and returns the 32-byte hash. Returns 0 on success, -1 on error.                                                                                                                                                                                                                              |
| `hashToHex()`     | Converts a 32-byte binary SHA256 hash into a 64-character lowercase hexadecimal string using `sprintf()` with `"%02x"` formatting.                                                                                                                                                                                                                                                                                                                                      |


### Shared Utilities (`utils/utils.c`)


| Function              | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `validateArguments()` | Validates command-line arguments shared by both client and server: checks argument count, validates IPv4 address format via `inet_pton()`, verifies the address is in the multicast range (224.0.0.0-239.255.255.255), validates the port number (numeric, 0-65535), and confirms the directory path exists and is a directory via `stat()` and `S_ISDIR()` (client only). Exits with an error message on any failure. |
| `setupSocket()`       | Creates a UDP socket and configures the address structure. In server mode, sets `SO_REUSEADDR` and `SO_REUSEPORT`, binds to `INADDR_ANY`. In client mode, only sets family and port (caller provides IP via `inet_pton()`).                                                                                                                                                                                            |


### FileInfo Data Structure

The server uses a singly-linked list of `FileInfo` nodes to track file registrations:

```c
#define MAXPEERS 100

struct FileInfo {
    char filename[100];
    char fullFileHash[65];
    char clientIP[MAXPEERS][INET_ADDRSTRLEN];
    int  clientPort[MAXPEERS];
    int  numberOfPeers;
    struct FileInfo *next;
};
```

- `**fullFileHash**` is the unique identifier; two files with the same hash are considered the same file regardless of filename.
- `**clientIP` / `clientPort**` are parallel arrays storing the IP and port of each client that registered this file.
- `**numberOfPeers**` tracks how many clients have registered this file (also serves as the next insertion index).
- `**next**` links to the next node for singly-linked list traversal.
- New nodes are inserted at the **head** of the list for O(1) insertion.

### Dual SHA256 Context Strategy

Rather than reading each file twice (once for per-chunk hashes, once for the full-file hash), the program maintains two simultaneous SHA256 contexts during a single read pass. The full-file context accumulates all bytes across every chunk, while separate per-chunk contexts are created and finalized for each 500 KB block. This approach processes each file in a single pass for efficiency.

### Libraries

- **cJSON** -- Lightweight JSON parser/generator for C. Used to build JSON metadata on the client and parse received JSON on the server.
- **OpenSSL EVP API** -- Provides the SHA256 hashing implementation via `EVP_DigestInit_ex()`, `EVP_DigestUpdate()`, and `EVP_DigestFinal_ex()`. Used by the client only.

## Files


| File                                      | Description                                                                                                        |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `client.c`                                | UDP multicast client: processes files, sends each file's JSON metadata individually                                |
| `server.c`                                | UDP multicast server: joins multicast group, receives JSON, registers files in linked list, displays file registry |
| `file_registry.c` / `file_registry.h`     | FileInfo linked list: find, create, register, and print file entries with client tracking                          |
| `file_processing.c` / `file_processing.h` | Core file chunking and SHA256 hashing logic                                                                        |
| `libs/cJSON.c` / `libs/cJSON.h`           | cJSON library for JSON serialization/deserialization                                                               |
| `utils/utils.c` / `utils/utils.h`         | Shared argument validation, socket setup utilities                                                                 |
| `makefile`                                | Build configuration for Linux                                                                                      |
| `makefile-mac`                            | Build configuration for macOS (Homebrew OpenSSL paths)                                                             |
| `input/AllFiles/`                         | Test data directory containing all 12 sample image files                                                           |
| `input/OneFile/`                          | Test data directory containing a single file (Agora.jpeg)                                                          |
| `input/TwoFiles/`                         | Test data directory containing two files (Agora.jpeg, AngkorWat.jpeg)                                              |


## Due Date

[Review Assignment Due Date](https://classroom.github.com/a/mz56G3Dy)