/*
 * libxml2-lite: 只实现 FFmpeg dashdec.c 用到的那一小撮 libxml2 API。
 * 目的：替掉完整 libxml2（每 ABI ~0.35MB 压缩体积），DASH 功能不变。
 *
 * dashdec.c 实际依赖：
 *   xmlReadMemory / xmlDocGetRootElement / xmlFirstElementChild / xmlNextElementSibling
 *   xmlGetProp / xmlNodeGetContent / xmlNodeSetContent / xmlNewNode
 *   xmlFree / xmlFreeDoc / xmlCheckVersion / xmlCleanupParser
 * 以及直接访问 xmlNode{type,name,children,properties} 与 xmlAttr{name,next,children}。
 */
#ifndef LIBXML_LITE_TREE_H
#define LIBXML_LITE_TREE_H

#include <stdlib.h>

#define LIBXML_VERSION 20914
#define LIBXML_DOTTED_VERSION "2.9.14"

typedef unsigned char xmlChar;

typedef struct _xmlNode xmlNode;
typedef xmlNode *xmlNodePtr;
typedef const xmlNode *xmlNodeConstPtr;
typedef struct _xmlAttr xmlAttr;
typedef xmlAttr *xmlAttrPtr;
typedef struct _xmlDoc xmlDoc;
typedef xmlDoc *xmlDocPtr;
typedef struct _xmlNs xmlNs;
typedef xmlNs *xmlNsPtr;

/* xmlElementType 中 dashdec 用到的几个 */
enum {
    XML_ELEMENT_NODE = 1,
    XML_ATTRIBUTE_NODE = 2,
    XML_TEXT_NODE = 3,
    XML_CDATA_SECTION_NODE = 4,
    XML_ENTITY_REF_NODE = 5,
    XML_ENTITY_NODE = 6,
    XML_PI_NODE = 7,
    XML_COMMENT_NODE = 8,
    XML_DOCUMENT_NODE = 9,
    XML_HTML_DOCUMENT_NODE = 13
};

struct _xmlNs {
    struct _xmlNs *next;
    int type;
    const xmlChar *href;
    const xmlChar *prefix;
};

struct _xmlAttr {
    const xmlChar *name;     /* 本地名（已去前缀） */
    xmlAttrPtr next;
    xmlNodePtr children;     /* 单个 TEXT 节点，存属性值 */
    xmlNodePtr parent;
};

struct _xmlNode {
    int type;
    const xmlChar *name;     /* 元素本地名（去前缀）；TEXT 节点为 NULL */
    xmlChar *content;        /* 仅 TEXT/CDATA 节点使用 */
    xmlNodePtr children;
    xmlNodePtr last;
    xmlNodePtr parent;
    xmlNodePtr next;
    xmlNodePtr prev;
    xmlAttrPtr properties;
    xmlNsPtr nsDef;
};

struct _xmlDoc {
    int type;
    xmlNodePtr children;     /* 根元素 */
    xmlNodePtr last;
};

#ifdef __cplusplus
extern "C" {
#endif

xmlNodePtr xmlDocGetRootElement(const xmlDoc *doc);
xmlNodePtr xmlFirstElementChild(xmlNodePtr parent);
xmlNodePtr xmlNextElementSibling(xmlNodePtr node);
xmlChar *xmlGetProp(xmlNodePtr node, const xmlChar *name);
xmlChar *xmlNodeGetContent(xmlNodePtr cur);
xmlNodePtr xmlNewNode(xmlNsPtr ns, const xmlChar *name);
void xmlFreeNode(xmlNodePtr cur);
void xmlNodeSetContent(xmlNodePtr cur, const xmlChar *content);
void xmlFree(void *mem);
int xmlStrlen(const xmlChar *str);
void *xmlRealloc(void *mem, size_t size);
xmlNodePtr xmlCopyNode(const xmlNode *node, int extended);
void xmlFreeDoc(xmlDocPtr cur);
void xmlCleanupParser(void);

#ifdef __cplusplus
}
#endif

#endif /* LIBXML_LITE_TREE_H */
