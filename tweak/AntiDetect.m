//
//  AntiDetect.m
//  台球世界 6.92 · 反外挂检测屏蔽（本地辅助专用）
//
//  原理（来自 2026-12-05 逆向，见 诊断报告.md 第九节）：
//    主二进制内置 App Attest + 动态库路径特征扫描反外挂模块
//    (0x100f15000-0x100f1b000)。检测结果以原子 OR 写入一个全局
//    风险位累加器，位于 __DATA,__bss 的 0x105682838（file offset=0，
//    不在文件里，是纯运行时内存变量）。
//
//    风险位有三处写入：0x100f156f4 / 0x100f158a4 / 0x100f15c70，
//    读取后走 App Attest 上报 (0x100f1ab74) 与会话校验。
//    命中关键字 Frida/Substrate/Tweak/TweakInject → 置位 0x400。
//
//  本方案只做一件事：运行时把风险位全局持续清零。
//    - 不改任何 __TEXT 代码字节（__bpseal 校验 __TEXT，硬改必闪退）
//    - 不碰代码签名（__bss 是数据段，可写，不参与签名页校验）
//    - 不改 dylib 路径名（KAlertPatch.dylib / KUKA 均不含特征关键字）
//
//  辅助本身只在本地画路线，不碰网络、不改数值 —— 屏蔽误报即可。
//
//  编译：clang -dynamiclib -arch arm64 -isysroot $SDK -miphoneos-version-min=15.0
//              -fobjc-arc -framework Foundation tweak/AntiDetect.m -o AntiDetect.dylib
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>

#define AD_LOG(fmt, ...) NSLog(@"[AntiDetect] " fmt, ##__VA_ARGS__)

/* 风险位全局相对 __TEXT 基址(0x100000000)的偏移 */
static const uintptr_t kRiskBitsOff   = 0x5682838;  /* 0x105682838 - 0x100000000 */
static const uintptr_t kCtxOff        = 0x5682808;  /* 0x105682808 证明上下文 */
static const uintptr_t kCtxAOff       = 0x5682840;  /* 0x105682840 */
static const uintptr_t kCtxBOff       = 0x5682858;  /* 0x105682858 会话对象 */
static const uintptr_t kCtxCOff       = 0x5682860;  /* 0x105682860 */

static uintptr_t gImageBase = 0;      /* 主二进制运行时基址 = slide + 0x100000000 */
static volatile uint32_t *pRisk = NULL;

/* 找到主可执行文件(image 0)的 slide。__TEXT vmaddr=0x100000000。 */
static uintptr_t ad_main_base(void) {
    int count = _dyld_image_count();
    for (int i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        /* image 0 通常就是主可执行文件；用 header 的 filetype 判定更稳 */
        const struct mach_header *mh = _dyld_get_image_header(i);
        if (!mh) continue;
        if (i == 0) {
            return (uintptr_t)_dyld_get_image_vmaddr_slide(i) + 0x100000000;
        }
    }
    return (uintptr_t)_dyld_get_image_vmaddr_slide(0) + 0x100000000;
}

/* 把该页临时改成可写。__bss 本来就可写，这里仅作兜底。 */
static void ad_ensure_writable(void *addr, size_t len) {
    vm_address_t a = (vm_address_t)addr;
    vm_address_t page = a & ~(vm_address_t)0x3fff;   /* 16K 页对齐 */
    vm_protect(mach_task_self(), page, 0x8000, 0,
               VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
}

/* 核心：清零所有检测风险位与残留证明会话 */
static void ad_scrub(void) {
    if (!gImageBase || !pRisk) return;

    /* 1) 主风险位：直接清零（原子写，避免与检测线程竞争后半字） */
    __c11_atomic_store((_Atomic uint32_t *)pRisk, 0, __ATOMIC_RELAXED);

    /* 2) 清关联会话/上下文指针，断掉上报链路上的证据对象。
     *    这些是 __bss 里的 Objective-C 对象指针，置 0 让上报拿到空。 */
    uintptr_t ctxA = gImageBase + kCtxAOff;   /* 0x...840 */
    uintptr_t ctxB = gImageBase + kCtxBOff;   /* 0x...858 */
    uintptr_t ctxC = gImageBase + kCtxCOff;   /* 0x...860 */
    if (*(volatile uintptr_t *)ctxA) *(volatile uintptr_t *)ctxA = 0;
    if (*(volatile uintptr_t *)ctxB) *(volatile uintptr_t *)ctxB = 0;
    if (*(volatile uintptr_t *)ctxC) *(volatile uintptr_t *)ctxC = 0;
}

@interface AntiDetect : NSObject
@end

@implementation AntiDetect

+ (void)load {
    gImageBase = ad_main_base();
    if (!gImageBase) {
        AD_LOG(@"无法定位主二进制基址，反检测未启用");
        return;
    }

    uintptr_t riskAddr = gImageBase + kRiskBitsOff;
    pRisk = (volatile uint32_t *)riskAddr;
    ad_ensure_writable((void *)(riskAddr & ~0x3fffULL), 0x8000);

    AD_LOG(@"主二进制基址=%#lx 风险位=%#lx (bss, file-offset=0)",
           (unsigned long)gImageBase, (unsigned long)riskAddr);

    /* 抢占启动窗口：立即清一次 */
    ad_scrub();

    /* 检测在登录/进房/切账号时反复写风险位，用高频定时器持续压制。
     * 0.25s 间隔足够覆盖所有检测写入点，CPU 开销可忽略。 */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        dispatch_source_t timer = dispatch_source_create(
            DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
            dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0));
        dispatch_source_set_timer(timer,
            dispatch_time(DISPATCH_TIME_NOW, 0),
            (uint64_t)(0.25 * NSEC_PER_SEC),
            (uint64_t)(0.05 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(timer, ^{
            ad_scrub();
        });
        dispatch_resume(timer);

        /* 应用生命周期节点也各清一次 */
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *n) { ad_scrub(); }];
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationWillEnterForegroundNotification
                        object:nil queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *n) { ad_scrub(); }];
    });
}

@end
