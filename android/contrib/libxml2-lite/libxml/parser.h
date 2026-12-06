#ifndef LIBXML_LITE_PARSER_H
#define LIBXML_LITE_PARSER_H

#include <libxml/tree.h>

/* 与 libxml2 一致：宏自带结尾分号，调用处不写分号 */
#define LIBXML_TEST_VERSION xmlCheckVersion(LIBXML_VERSION);

#ifdef __cplusplus
extern "C" {
#endif

/* 只支持 dashdec 用到的调用形态：以内存缓冲区解析一小段 XML */
xmlDocPtr xmlReadMemory(const char *buffer, int size,
                        const char *URL, const char *encoding, int options);
void xmlCheckVersion(int version);

#ifdef __cplusplus
}
#endif

#endif /* LIBXML_LITE_PARSER_H */
