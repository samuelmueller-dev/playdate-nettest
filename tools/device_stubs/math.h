/* Minimal math.h for Playdate ARM build */
#ifndef _MATH_H
#define _MATH_H

float  sinf(float x);
float  cosf(float x);
float  sqrtf(float x);
float  fabsf(float x);
float  floorf(float x);
float  ceilf(float x);
float  fmodf(float x, float y);
float  atan2f(float y, float x);
float  roundf(float x);
double sin(double x);
double cos(double x);
double sqrt(double x);
double fabs(double x);
double floor(double x);
double ceil(double x);
double fmod(double x, double y);
double atan2(double y, double x);
double round(double x);
double log(double x);
double pow(double x, double y);
float  powf(float x, float y);
float  log2f(float x);
double log2(double x);

#define M_PI 3.14159265358979323846
#define INFINITY (__builtin_inff())
#define NAN (__builtin_nanf(""))

#endif
