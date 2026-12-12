#include <pthread.h>
#include <stdint.h>

static pthread_mutex_t fence_mutex = PTHREAD_MUTEX_INITIALIZER;

static void lock(void)
{
    pthread_mutex_lock(&fence_mutex);
}

static void unlock(void)
{
    pthread_mutex_unlock(&fence_mutex);
}

void ijk_sync_synchronize(void) __asm__("__sync_synchronize");
void ijk_sync_synchronize(void)
{
    lock();
    unlock();
}

int ijk_sync_val_compare_and_swap_4(volatile int *ptr, int old_value, int new_value)
    __asm__("__sync_val_compare_and_swap_4");
int ijk_sync_val_compare_and_swap_4(volatile int *ptr, int old_value, int new_value)
{
    uint32_t previous;
    lock();
    previous = *(volatile uint32_t *)ptr;
    if (previous == (uint32_t)old_value)
        *(volatile uint32_t *)ptr = (uint32_t)new_value;
    unlock();
    return (int)previous;
}

int ijk_sync_lock_test_and_set_4(volatile int *ptr, int value)
    __asm__("__sync_lock_test_and_set_4");
int ijk_sync_lock_test_and_set_4(volatile int *ptr, int value)
{
    uint32_t previous;
    lock();
    previous = *(volatile uint32_t *)ptr;
    *(volatile uint32_t *)ptr = (uint32_t)value;
    unlock();
    return (int)previous;
}

int ijk_sync_fetch_and_add_4(volatile int *ptr, int value)
    __asm__("__sync_fetch_and_add_4");
int ijk_sync_fetch_and_add_4(volatile int *ptr, int value)
{
    uint32_t previous;
    lock();
    previous = *(volatile uint32_t *)ptr;
    *(volatile uint32_t *)ptr = previous + (uint32_t)value;
    unlock();
    return (int)previous;
}

int ijk_sync_fetch_and_sub_4(volatile int *ptr, int value)
    __asm__("__sync_fetch_and_sub_4");
int ijk_sync_fetch_and_sub_4(volatile int *ptr, int value)
{
    uint32_t previous;
    lock();
    previous = *(volatile uint32_t *)ptr;
    *(volatile uint32_t *)ptr = previous - (uint32_t)value;
    unlock();
    return (int)previous;
}
