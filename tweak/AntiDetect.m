//
//  AntiDetect.m  v2 (保守启动安全版)
//  台球世界 6.92 · 反外挂检测屏蔽（本地辅助专用）
//
//  v2 修复（2026-12-05 晚）：v1 在 +load 里把 0x105682840/858/860 三个
//  __DATA 地址当成 Objective-C 对象指针清零，但这三处其实是证明上下文与
//  上报包组装读点（诊断报告 0x100f16804/0x100f16e40 读 0x105682858），
//  清零破坏 App 内部状态机 → 全能签安装后进入主界面闪退。
//
//  v2 只做一件安全的事：把唯一的风险标志累加器 0x105682838 持续清零。
//    - 不 vm_protect（__bss 本来就可写，改页保护在全能签下可能触发异常）
//    - 不碰任何其它全局地址
//    - 不改任何 __TEXT 代码字节（__bpseal 校验 __TEXT）
//    - 不改签名、不碰 dylib 路径名
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>

#define AD_LOG(fmt, ...) NSLog(@"[AntiDetect] " fmt, ##__VA_ARGS__)

/* 主二进制 __TEXT vmaddr = 0x100000000；风险位 = 0x105682838 */
static const uintptr_t kRiskBitsOff = 0x5682838;
static uintptr_t gImageBase = 0;
static volatile uint32_t *pRisk = NULL;

static uintptr_t ad_main_base(void) {
    /* image 0 就是主可执行文件 */
    return (uintptr_t)_dyld_get_image_vmaddr_slide(0) + 0x100000000;
}

/* 只清零风险标志累加器，其它全局一律不碰 */
static void ad_scrub(void) {
    if (!pRisk) return;
    __c11_atomic_store((_Atomic uint32_t *)pRisk, 0, __ATOMIC_RELAXED);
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
    pRisk = (volatile uint32_t *)(gImageBase + kRiskBitsOff);
    AD_LOG(@"v2 启动：风险位=%#lx（只清此一处）", (unsigned long)(uintptr_t)pRisk);

    /* 立即清一次，抢占启动窗口 */
    ad_scrub();

    /* 高频定时器持续压制检测线程写入（0.25s） */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        dispatch_source_t timer = dispatch_source_create(
            DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
            dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0));
        dispatch_source_set_timer(timer,
            dispatch_time(DISPATCH_TIME_NOW, 0),
            (uint64_t)(0.25 * NSEC_PER_SEC),
            (uint64_t)(0.05 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(timer, ^{ ad_scrub(); });
        dispatch_resume(timer);

        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *n) { ad_scrub(); }];
    });
}

@end
