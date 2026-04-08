# ================================================================
# Makefile - Lab 4: JSON Data Reception and Formatting
# Author: Elijah Heimsoth
# Date: 03/17/2026
# ================================================================

CC = gcc
CFLAGS = -Wall -g

C_SRCS = client.c cJSON.c file_processing.c utils/utils.c
C_HDRS = cJSON.h file_processing.h utils/utils.h
# C_ARRAY_SRCS = client_send_array.c cJSON.c file_processing.c utils/utils.c

S_SRCS = server.c cJSON.c utils/utils.c
S_HDRS = cJSON.h utils/utils.h

LIBS = -lssl -lcrypto

all: client server

# Client: file processing + cJSON + utils + OpenSSL
client: $(C_SRCS) $(C_HDRS)
	$(CC) $(CFLAGS) -o client $(C_SRCS) $(LIBS)

# Server: cJSON + utils (no OpenSSL, no file_processing)
server: $(S_SRCS) $(S_HDRS)
	$(CC) $(CFLAGS) -o server $(S_SRCS)

# client_send_array: $(C_ARRAY_SRCS) $(C_HDRS)
# 	$(CC) $(CFLAGS) -o client_send_array $(C_ARRAY_SRCS) $(LIBS)

clean:
	rm -rf client server client.dSYM/ server.dSYM/
# clean:
# 	rm -rf client server client_send_array client.dSYM/ server.dSYM/ client_send_array.dSYM/
