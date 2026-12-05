// Minimal Arduino.h stand-in for compiling FreematicsPlus OBD code on a
// development host. Time is virtual: delay() advances the clock instantly.
#ifndef HOST_ARDUINO_STUB_H
#define HOST_ARDUINO_STUB_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <algorithm>

typedef uint8_t byte;
using std::min;
using std::max;

uint32_t millis();
void delay(uint32_t ms);
#endif
