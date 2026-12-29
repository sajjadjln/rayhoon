#include <stdint.h>
void *ray_new(void);
void ray_add(void *,const char *,const char *);
intptr_t ray_search(const void *,const char *,intptr_t *);
void ray_free(void *);
