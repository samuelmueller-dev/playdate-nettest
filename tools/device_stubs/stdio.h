/* Minimal stdio.h for Playdate ARM build */
#ifndef _STDIO_H
#define _STDIO_H

#include <stdint.h>

typedef void FILE;

int snprintf(char *str, size_t size, const char *format, ...);
int sprintf(char *str, const char *format, ...);

#endif
