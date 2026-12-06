/*
 * libxml2-lite 的最小 xmlversion.h。
 * FFmpeg 的 configure 会做 require_pkg_config(... libxml2/libxml/xmlversion.h xmlCheckVersion)，
 * 这个文件必须存在，且 lib 里必须有 xmlCheckVersion 符号。
 */
#ifndef LIBXML_LITE_XMLVERSION_H
#define LIBXML_LITE_XMLVERSION_H

#define LIBXML_DOTTED_VERSION "2.9.14"
#define LIBXML_VERSION 20914
#define LIBXML_VERSION_STRING "20914"

#ifdef __cplusplus
extern "C" {
#endif

void xmlCheckVersion(int version);

#ifdef __cplusplus
}
#endif

#endif /* LIBXML_LITE_XMLVERSION_H */
