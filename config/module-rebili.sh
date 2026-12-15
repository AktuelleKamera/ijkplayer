# ReBiliClient VOD, live, local MP4/MP3/FLAC, PNG capture and MP4 export.
. "$FF_BUILD_ROOT/../../config/module-lite.sh"
export COMMON_FF_CFG_FLAGS="$COMMON_FF_CFG_FLAGS --enable-zlib --disable-avfilter --disable-protocols --enable-protocol=file,pipe,async,cache,crypto,http,https,httpproxy,tcp,tls,udp,rtmp,rtmpt,ijk* --enable-demuxer=dash,mov,hls,flv,mpegts --enable-muxer=mov,mp4 --enable-decoder=h264,hevc,aac,mp3,flac,mpeg4,h263,amrnb --enable-bsf=aac_adtstoasc,h264_mp4toannexb,hevc_mp4toannexb --enable-runtime-cpudetect"
