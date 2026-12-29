#include "../../core/ray.h"
typedef struct {uint32_t busy,idle;} Ticks;
int cpuTicks(Ticks *value);
double memoryFraction(uint64_t total);
int chargePercent(void);
double footprintMB(void);
double processCPU(void);
