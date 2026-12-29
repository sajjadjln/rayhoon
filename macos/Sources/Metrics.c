#include "Bridge.h"
#include <mach/mach.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>
int cpuTicks(Ticks *value){
 host_cpu_load_info_data_t info;
 mach_msg_type_number_t count=HOST_CPU_LOAD_INFO_COUNT;
 host_t host=mach_host_self();
 kern_return_t rc=host_statistics(host,HOST_CPU_LOAD_INFO,(host_info_t)&info,&count);
 mach_port_deallocate(mach_task_self(),host);
 if(rc!=KERN_SUCCESS)return 0;
 value->busy=info.cpu_ticks[CPU_STATE_USER]+info.cpu_ticks[CPU_STATE_SYSTEM]+info.cpu_ticks[CPU_STATE_NICE];
 value->idle=info.cpu_ticks[CPU_STATE_IDLE];return 1;
}
double memoryFraction(uint64_t total){
 vm_statistics64_data_t vm;
 mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;
 host_t host=mach_host_self();
 kern_return_t rc=host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&vm,&count);
 mach_port_deallocate(mach_task_self(),host);
 if(rc!=KERN_SUCCESS||!total)return -1;
 return ((double)vm.internal_page_count-vm.purgeable_count+vm.wire_count+vm.compressor_page_count)*vm_page_size/total;
}
int chargePercent(void){
 CFTypeRef info=IOPSCopyPowerSourcesInfo(); if(!info)return -1;
 CFArrayRef sources=IOPSCopyPowerSourcesList(info);
 int result=-1;
 for(CFIndex i=0;sources&&i<CFArrayGetCount(sources);i++){
 CFDictionaryRef d=IOPSGetPowerSourceDescription(info,CFArrayGetValueAtIndex(sources,i));if(!d)continue;
 CFStringRef type=CFDictionaryGetValue(d,CFSTR(kIOPSTypeKey));
 if(!type || !CFEqual(type,CFSTR(kIOPSInternalBatteryType)))continue;
 CFNumberRef now=CFDictionaryGetValue(d,CFSTR(kIOPSCurrentCapacityKey)),max=CFDictionaryGetValue(d,CFSTR(kIOPSMaxCapacityKey));
 int n,m;
 if(now&&max&&CFNumberGetValue(now,kCFNumberIntType,&n)&&CFNumberGetValue(max,kCFNumberIntType,&m)&&m>0)result=n*100/m;
 }
 if(sources)CFRelease(sources);CFRelease(info);return result;
}
double footprintMB(void){
 task_vm_info_data_t info; mach_msg_type_number_t count=TASK_VM_INFO_COUNT;
 if(task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&info,&count)!=KERN_SUCCESS)return -1;
 return info.phys_footprint/1048576.;
}
#include <libproc.h>
#include <mach/mach_time.h>
#include <unistd.h>
double processCPU(void){
 struct rusage_info_v4 r={0};
 mach_timebase_info_data_t tb;
 mach_timebase_info(&tb);
 if(proc_pid_rusage(getpid(),RUSAGE_INFO_V4,(rusage_info_t*)&r))return -1;
 return (r.ri_user_time+r.ri_system_time)*1e-9*tb.numer/tb.denom;
}
