# ReBiliClient 专属构建

基线为 zisekongling/ijkplayer 的 49bb2734。使用 bash android/rebili.sh，或手动运行 ReBili native 工作流，每次仅选择一个架构。不要直接使用上游的全架构入口。

## 平台与配置

* 默认 armv7a 和可选 x86 的目标平台是 android-9，arm64 是 android-21。客户端自身继续使用 minSdk 19。
* 专属入口仅使用 Clang、ANativeWindow 和 OpenSL ES。未启用旧私有 Surface 或 GCC 路径。现代 ndk-build 需要 android-21 作为前端占位，32 位编译及链接另传 --target 和 API 9 sysroot。旧 NDK 只提供平台头文件与链接桩，需核对最终 ELF 及真机加载。上游其他入口仍保留。
* Linux x86_64 构建需要 ANDROID_NDK_R30、RB_API9_PLATFORMS（仅 32 位，指向 platforms/android-9）与 IJK_WOLFSSL_ROOT。参考 .github/workflows/rebili.yml 的固定版本。Windows 检出若遇到上游特殊链接文件，使用 core.symlinks=false。
* bash android/rebili.sh armv7a check 检查目标选择。完整构建执行 bash android/rebili.sh armv7a，产物在 android/contrib/build/rebili-armv7a-api9/libs/armeabi-v7a。
* RB_ES3=1 在支持的 EGL 配置上尝试 ES3 上下文并保留现有着色器，创建或绑定失败时回退 ES2。RB_ES3=0 强制原有 ES2 路径。RB_VULKAN=1 开启实验性 Vulkan 1.0 软解视频显示，默认关闭。仅在 API 24 及以上动态加载。I420、GLES 模式 YV12 支持 BT.709 限幅转换与双线性缩放。要求偶数尺寸、方形像素、画面和窗口比例一致、窗口无旋转变换，且每边不超过 4096。共享弹幕和硬解沿用原有路径。失败后该 Surface 继续走原路径，换 Surface 后可重试。仅改变显示，不改变解码和音频时钟。
* 修改 ijkmedia/ijksdl/android/rebili.comp 后使用 NDK glslc --target-env=vulkan1.0 -O -mfmt=c rebili.comp -o rebili.comp.inc 更新内嵌着色器。实际运行需检查日志 Vulkan compute，真机对比功耗、首帧、切后台、旋转、丢帧率和声画同步。
* 视频软解只对至少四核、尺寸已知且长边不超过 864、短边不超过 480 的 AVC 默认用四线程，显式线程设置优先。HEVC 继续自动。
* config/module-rebili.sh 保留 DASH、libxml2-lite、HLS、FLV、MP4、AVC、HEVC、AAC、PNG 和 wolfSSL 所需协议，关闭 AVFilter 并裁剪协议及位流过滤器。未验证其他格式或在线直播功能等价性。

## 单播放器点播接入

使用同批编译的三库与本分支 Java 包。在新建 IjkMediaPlayer 后调用 player.setReBiliDash(videoUrl, audioUrl, timelengthMs)，随后按常规设置 Surface、监听和 prepareAsync。时间使用 B 站 playurl.timelength 毫秒值。仅传入账号有权播放的 HTTPS 单文件 fMP4 双轨。不要将签名地址打印到日志。保留一份原合流地址供调用方在失败后重建播放器。

既有 JNI IMediaDataSource 只读取小型静态 MPD，FFmpeg dashdec 自行读取两个 BaseURL。无 Java 媒体分片虚拟合并，无第二个播放器。当前入口不实现动态码率切换、AV1 解码或额外账号授权。既有播放页需在接入时选好轨道。旧版 librbdash.so 仅适配旧解码库，不能混用。

## 验证边界

本机 ARM64 使用 NDK r27 和本仓库已有 CI FFmpeg 库做 JNI、SDL 编译及链接检查。它不能代替完整新配置构建。桌面端用裁剪的 FFmpeg 4.4.8 与 libxml2-lite 实测 480P、1080P 和 4K 离线解封装与跳转。宿主测试使用本地文件路径，跳过 TLS 与 PNG，不能证明 Android 网络播放、硬解、实际口型、功耗或性能。API 19 真机与精简 ROM 需测试冷启动、首帧、快进、退回后台、长播、切换清晰度和网络中断。
