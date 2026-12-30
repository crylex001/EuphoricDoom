/* Old Euphoria 4.1.0 runtime (eu.a) references glibc's removed *_finite aliases. */
#include <math.h>
double __log_finite(double x) { return log(x); }
long double __powl_finite(long double x, long double y) { return powl(x, y); }
