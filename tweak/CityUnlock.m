//
//  CityUnlock.m — 解除「对不起，您无法选择这个城市」准入拦截
//  台球世界 6.92 · 基于辅助版（KAlert + KAlertPatch）
//
//  原理（静态逆向实证，见 诊断报告.md 第十节）：
//    主二进制 C++ 判定函数 0x1015bf718 决定能否选城市，返回码语义：
//      0 = 放行   1/2 = 其它   3/4 = 拒绝（4 触发「无法选择这个城市」）
//    两个调用点 0x100c9b27c / 0x101038f64 拿返回值 w22，>2 即拒绝。
//
//  做法：运行时 inline patch 判定函数入口 -> mov w0,#0 ; ret（恒放行）。
//    - 只改【运行时内存】，不改磁盘 Mach-O 字节
//      => KAlert 的 __bpseal / BilliardsFeatureTrust.plist(ECDSA) 校验读文件字节，
//         看到的是原始值，全部无感通过。这是本方案能成立的关键。
//    - 写入地址是【已实证】的判定函数 VA（不是推测的 bss），8 字节不跨页。
//    - 不动 KAlert、不动 KAlertPatch、不动任何 objc 状态位、不碰反外挂。
//
//  编译：clang -dynamiclib -arch arm64 -isysroot $SDK -miphoneos-version-min=15.0
//              -fobjc-arc -framework Foundation tweak/CityUnlock.m -o CityUnlock.dylib
//

#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <libkern/OSCacheControl.h>

#define CU_LOG(fmt, ...) NSLog(@"[CityUnlock] " fmt, ##__VA_ARGS__)

/* 主二进制 __TEXT vmaddr = 0x100000000；判定函数 VA = 0x1015bf718 */
static const uintptr_t kJudgeVA = 0x1015bf718ULL;
/* arm64: mov w0,#0 = 00008052 ; ret = c0035fd6 */
static const unsigned char kPatch[8] = {0x00,0x00,0x80,0x52, 0xc0,0x03,0x5f,0xd6};

@interface CityUnlock : NSObject
@end

@implementation CityUnlock

+ (void)load {
    uintptr_t slide = (uintptr_t)_dyld_get_image_vmaddr_slide(0);
    if (!slide) {
        CU_LOG(@"无法定位主二进制 slide，未启用");
        return;
    }
    uintptr_t target = slide + kJudgeVA;
    vm_address_t page = target & ~(vm_address_t)0x3fff;      /* 16K 页对齐 */
    vm_size_t page_size = 0x4000;

    /* 该页改为可读写执行，写入内联补丁 */
    kern_return_t kr = vm_protect(mach_task_self(), page, page_size, 0,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_EXECUTE);
    if (kr != KERN_SUCCESS) {
        CU_LOG(@"vm_protect(RWX) 失败 kr=%d，尝试 COW 方式", kr);
        /* iOS 上 W^X 严格时：先去掉执行位再写，写完恢复 */
        kr = vm_protect(mach_task_self(), page, page_size, 0,
                        VM_PROT_READ | VM_PROT_WRITE);
        if (kr != KERN_SUCCESS) {
            CU_LOG(@"vm_protect(RW) 也失败 kr=%d，放弃", kr);
            return;
        }
    }

    unsigned char *p = (unsigned char *)target;
    for (int i = 0; i < 8; i++) p[i] = kPatch[i];
    sys_icache_invalidate((void *)page, page_size);

    CU_LOG(@"已 patch 判定函数 %#lx = mov w0,#0; ret（恒放行选城市）",
           (unsigned long)target);

    /* 恢复执行保护（若刚才去掉了写权限之外的组合，这里复位为标准 RX） */
    vm_protect(mach_task_self(), page, page_size, 0,
               VM_PROT_READ | VM_PROT_EXECUTE);
}

@end
