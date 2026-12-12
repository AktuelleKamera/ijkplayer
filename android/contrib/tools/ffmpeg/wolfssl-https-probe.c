/* Minimal on-device FFmpeg HTTPS/WolfSSL smoke probe. */
#include <stdio.h>
#include <string.h>
#include "libavformat/avformat.h"
#include "libavutil/error.h"
#include "libavutil/dict.h"

int main(int argc, char **argv)
{
    AVFormatContext *format = NULL;
    AVPacket packet;
    AVDictionary *options = NULL;
    int ret, i, packets = 0;

    if (argc < 2 || argc > 3) {
        fprintf(stderr, "usage: %s https://host/path.ts [verify]\n", argv[0]);
        return 2;
    }
    avformat_network_init();
    if (argc == 3 && !strcmp(argv[2], "verify")) {
        av_dict_set(&options, "tls_verify", "1", 0);
        av_dict_set(&options, "ca_file", "/data/local/tmp/ijk-wolfssl-ca.pem", 0);
    }
    ret = avformat_open_input(&format, argv[1], NULL, &options);
    av_dict_free(&options);
    if (ret < 0) {
        char error[AV_ERROR_MAX_STRING_SIZE];
        av_strerror(ret, error, sizeof(error));
        fprintf(stderr, "open: %s (%d)\n", error, ret);
        return 1;
    }
    ret = avformat_find_stream_info(format, NULL);
    if (ret < 0) {
        fprintf(stderr, "stream-info failed: %d\n", ret);
        avformat_close_input(&format);
        return 1;
    }
    printf("streams=%u duration=%lld\n", format->nb_streams,
           (long long)format->duration);
    av_init_packet(&packet);
    for (i = 0; i < 30; i++) {
        ret = av_read_frame(format, &packet);
        if (ret < 0) break;
        packets++;
        av_packet_unref(&packet);
    }
    avformat_close_input(&format);
    avformat_network_deinit();
    printf("packets=%d read_result=%d\n", packets, ret);
    return packets > 0 ? 0 : 1;
}
