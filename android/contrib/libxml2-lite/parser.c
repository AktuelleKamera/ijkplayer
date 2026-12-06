/*
 * libxml2-lite 实现：仅覆盖 FFmpeg dashdec.c 所需 API。
 * 解析范围：元素 / 属性 / 文本 / CDATA / 注释 / PI / DOCTYPE，含实体解码。
 * 命名空间按 libxml2 语义处理：节点与属性只保留本地名（去 "prefix:"），
 * xmlns / xmlns:* 声明不进 properties。
 */
#include <libxml/tree.h>
#include <libxml/parser.h>

#include <stdlib.h>
#include <string.h>

typedef struct {
    const char *p;
    const char *end;
} XL_Parser;

/* ---------------- 基础工具 ---------------- */

static char *xl_strdup(const char *s)
{
    size_t n;
    char *d;
    if (!s) return NULL;
    n = strlen(s);
    d = (char *)malloc(n + 1);
    if (!d) return NULL;
    memcpy(d, s, n + 1);
    return d;
}

static char *xl_strndup(const char *s, size_t n)
{
    char *d = (char *)malloc(n + 1);
    if (!d) return NULL;
    memcpy(d, s, n);
    d[n] = '\0';
    return d;
}

static int xl_is_space(unsigned char c)
{
    return c == ' ' || c == '\t' || c == '\r' || c == '\n';
}

static int xl_is_name_start(unsigned char c)
{
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c >= 0x80;
}

static int xl_is_name_char(unsigned char c)
{
    return xl_is_name_start(c) || (c >= '0' && c <= '9') || c == '-' || c == '.' || c == ':';
}

static void xl_skip_space(XL_Parser *ps)
{
    while (ps->p < ps->end && xl_is_space((unsigned char)*ps->p)) ps->p++;
}

static int xl_starts(const XL_Parser *ps, const char *lit)
{
    size_t n = strlen(lit);
    if ((size_t)(ps->end - ps->p) < n) return 0;
    return memcmp(ps->p, lit, n) == 0;
}

/* 去命名空间前缀，取本地名 */
static char *xl_local_name(const char *s, size_t len)
{
    size_t i;
    size_t start = 0;
    for (i = 0; i < len; i++) {
        if (s[i] == ':') start = i + 1;
    }
    return xl_strndup(s + start, len - start);
}

/* ---------------- 实体解码 ---------------- */

/* 返回实体名（不含前导 '&'）的长度，含结尾 ';' */
static int xl_named_entity(const char *s, size_t avail, char *out)
{
    if (avail >= 4 && memcmp(s, "amp;", 4) == 0) { *out = '&'; return 4; }
    if (avail >= 3 && memcmp(s, "lt;", 3) == 0) { *out = '<'; return 3; }
    if (avail >= 3 && memcmp(s, "gt;", 3) == 0) { *out = '>'; return 3; }
    if (avail >= 5 && memcmp(s, "quot;", 5) == 0) { *out = '"'; return 5; }
    if (avail >= 5 && memcmp(s, "apos;", 5) == 0) { *out = '\''; return 5; }
    return 0;
}

static char *xl_decode(const char *s, size_t len)
{
    char *out = (char *)malloc(len + 1);
    size_t i = 0;
    size_t o = 0;
    if (!out) return NULL;
    while (i < len) {
        if (s[i] == '&') {
            char c = 0;
            int used = xl_named_entity(s + i + 1, len - i - 1, &c);
            if (used > 0) {
                out[o++] = c;
                i += (size_t)used + 1;
                continue;
            }
            if (i + 1 < len && s[i + 1] == '#') {
                size_t j = i + 2;
                long code = 0;
                int hex = 0;
                int any = 0;
                if (j < len && (s[j] == 'x' || s[j] == 'X')) { hex = 1; j++; }
                while (j < len && s[j] != ';') {
                    int d = -1;
                    char ch = s[j];
                    if (ch >= '0' && ch <= '9') d = ch - '0';
                    else if (hex && ch >= 'a' && ch <= 'f') d = ch - 'a' + 10;
                    else if (hex && ch >= 'A' && ch <= 'F') d = ch - 'A' + 10;
                    if (d < 0) break;
                    code = code * (hex ? 16 : 10) + d;
                    j++;
                    any = 1;
                }
                if (any && j < len && s[j] == ';') {
                    if (code < 0x80) {
                        out[o++] = (char)code;
                    } else if (code < 0x800) {
                        out[o++] = (char)(0xC0 | (code >> 6));
                        out[o++] = (char)(0x80 | (code & 0x3F));
                    } else if (code < 0x10000) {
                        out[o++] = (char)(0xE0 | (code >> 12));
                        out[o++] = (char)(0x80 | ((code >> 6) & 0x3F));
                        out[o++] = (char)(0x80 | (code & 0x3F));
                    } else {
                        out[o++] = (char)(0xF0 | (code >> 18));
                        out[o++] = (char)(0x80 | ((code >> 12) & 0x3F));
                        out[o++] = (char)(0x80 | ((code >> 6) & 0x3F));
                        out[o++] = (char)(0x80 | (code & 0x3F));
                    }
                    i = j + 1;
                    continue;
                }
            }
        }
        out[o++] = s[i++];
    }
    out[o] = '\0';
    return out;
}

/* ---------------- 节点管理 ---------------- */

static xmlNodePtr xl_new_node(int type, const char *name)
{
    xmlNodePtr n = (xmlNodePtr)calloc(1, sizeof(xmlNode));
    if (!n) return NULL;
    n->type = type;
    if (name) {
        n->name = (const xmlChar *)xl_strdup(name);
    }
    return n;
}

static xmlNodePtr xl_new_text(char *owned)
{
    xmlNodePtr n;
    if (!owned) return NULL;
    n = (xmlNodePtr)calloc(1, sizeof(xmlNode));
    if (!n) {
        free(owned);
        return NULL;
    }
    n->type = XML_TEXT_NODE;
    n->content = (xmlChar *)owned;
    return n;
}

static void xl_append_child(xmlNodePtr parent, xmlNodePtr child)
{
    if (!parent || !child) return;
    child->parent = parent;
    child->prev = parent->last;
    if (parent->last) parent->last->next = child;
    else parent->children = child;
    parent->last = child;
}

static void xl_append_attr(xmlNodePtr node, xmlAttrPtr attr)
{
    xmlAttrPtr *pp;
    if (!node || !attr) return;
    attr->parent = node;
    pp = &node->properties;
    while (*pp) pp = &(*pp)->next;
    *pp = attr;
}

static void xl_free_node_list(xmlNodePtr n)
{
    while (n) {
        xmlNodePtr next = n->next;
        xmlNodePtr child = n->children;
        xmlAttrPtr a = n->properties;
        while (a) {
            xmlAttrPtr an = a->next;
            if (a->children) xl_free_node_list(a->children);
            if (a->name) free((void *)a->name);
            free(a);
            a = an;
        }
        if (child) xl_free_node_list(child);
        if (n->name) free((void *)n->name);
        if (n->content) free(n->content);
        free(n);
        n = next;
    }
}

/* ---------------- 解析 ---------------- */

static void xl_skip_comment(XL_Parser *ps)
{
    ps->p += 4; /* "<!--" */
    while (ps->p < ps->end && !xl_starts(ps, "-->")) ps->p++;
    if (ps->p < ps->end) ps->p += 3;
}

static void xl_skip_pi(XL_Parser *ps)
{
    ps->p += 2; /* "<?" */
    while (ps->p < ps->end && !xl_starts(ps, "?>")) ps->p++;
    if (ps->p < ps->end) ps->p += 2;
}

static void xl_skip_decl(XL_Parser *ps)
{
    int depth = 0;
    ps->p += 2; /* "<!" */
    while (ps->p < ps->end) {
        char c = *ps->p;
        if (c == '[') depth++;
        else if (c == ']') { if (depth > 0) depth--; }
        else if (c == '>' && depth == 0) { ps->p++; break; }
        ps->p++;
    }
}

static int xl_is_ns_decl(const char *name, size_t len)
{
    if (len == 5 && memcmp(name, "xmlns", 5) == 0) return 1;
    if (len > 6 && memcmp(name, "xmlns:", 6) == 0) return 1;
    return 0;
}

static xmlNodePtr xl_parse_element(XL_Parser *ps, int depth)
{
    const char *name_start;
    size_t name_len;
    xmlNodePtr node;
    int self_close = 0;

    if (depth > 64) return NULL;

    ps->p++; /* '<' */
    name_start = ps->p;
    while (ps->p < ps->end && xl_is_name_char((unsigned char)*ps->p)) ps->p++;
    name_len = (size_t)(ps->p - name_start);
    if (name_len == 0) return NULL;

    node = xl_new_node(XML_ELEMENT_NODE, NULL);
    if (!node) return NULL;
    node->name = (const xmlChar *)xl_local_name(name_start, name_len);
    if (!node->name) {
        free(node);
        return NULL;
    }

    /* 属性列表 */
    for (;;) {
        const char *an_start;
        const char *av_start;
        size_t an_len;
        size_t av_len;
        char quote;

        xl_skip_space(ps);
        if (ps->p >= ps->end) break;
        if (*ps->p == '/') {
            self_close = 1;
            ps->p++;
            xl_skip_space(ps);
            if (ps->p < ps->end && *ps->p == '>') ps->p++;
            break;
        }
        if (*ps->p == '>') {
            ps->p++;
            break;
        }
        an_start = ps->p;
        while (ps->p < ps->end && xl_is_name_char((unsigned char)*ps->p)) ps->p++;
        an_len = (size_t)(ps->p - an_start);
        if (an_len == 0) {
            ps->p++; /* 容错：跳过意外字符 */
            continue;
        }
        xl_skip_space(ps);
        if (ps->p >= ps->end || *ps->p != '=') {
            continue; /* 无值属性，忽略 */
        }
        ps->p++;
        xl_skip_space(ps);
        if (ps->p >= ps->end) break;
        quote = *ps->p;
        if (quote != '"' && quote != '\'') continue;
        ps->p++;
        av_start = ps->p;
        while (ps->p < ps->end && *ps->p != quote) ps->p++;
        av_len = (size_t)(ps->p - av_start);
        if (ps->p < ps->end) ps->p++;

        if (!xl_is_ns_decl(an_start, an_len)) {
            xmlAttrPtr attr = (xmlAttrPtr)calloc(1, sizeof(xmlAttr));
            xmlNodePtr text;
            if (!attr) break;
            attr->name = (const xmlChar *)xl_local_name(an_start, an_len);
            text = xl_new_text(xl_decode(av_start, av_len));
            if (text) {
                text->parent = (xmlNodePtr)attr;
                attr->children = text;
            }
            xl_append_attr(node, attr);
        }
    }

    if (self_close) return node;

    /* 内容 */
    for (;;) {
        if (ps->p >= ps->end) break;
        if (*ps->p == '<') {
            if (xl_starts(ps, "</")) {
                ps->p += 2;
                while (ps->p < ps->end && *ps->p != '>') ps->p++;
                if (ps->p < ps->end) ps->p++;
                break;
            }
            if (xl_starts(ps, "<!--")) {
                xl_skip_comment(ps);
                continue;
            }
            if (xl_starts(ps, "<![CDATA[")) {
                const char *cs;
                size_t cl;
                ps->p += 9;
                cs = ps->p;
                while (ps->p < ps->end && !xl_starts(ps, "]]>")) ps->p++;
                cl = (size_t)(ps->p - cs);
                xl_append_child(node, xl_new_text(xl_strndup(cs, cl)));
                if (ps->p < ps->end) ps->p += 3;
                continue;
            }
            if (xl_starts(ps, "<?")) {
                xl_skip_pi(ps);
                continue;
            }
            if (xl_starts(ps, "<!")) {
                xl_skip_decl(ps);
                continue;
            }
            {
                xmlNodePtr child = xl_parse_element(ps, depth + 1);
                if (!child) break;
                xl_append_child(node, child);
            }
        } else {
            const char *ts = ps->p;
            size_t tl;
            while (ps->p < ps->end && *ps->p != '<') ps->p++;
            tl = (size_t)(ps->p - ts);
            xl_append_child(node, xl_new_text(xl_decode(ts, tl)));
        }
    }

    return node;
}

/* ---------------- 对外 API ---------------- */

xmlDocPtr xmlReadMemory(const char *buffer, int size,
                        const char *URL, const char *encoding, int options)
{
    XL_Parser ps;
    xmlDocPtr doc;

    (void)URL;
    (void)encoding;
    (void)options;

    if (!buffer || size <= 0) return NULL;

    ps.p = buffer;
    ps.end = buffer + size;

    /* 跳过 UTF-8 BOM */
    if ((size_t)(ps.end - ps.p) >= 3 &&
        (unsigned char)ps.p[0] == 0xEF &&
        (unsigned char)ps.p[1] == 0xBB &&
        (unsigned char)ps.p[2] == 0xBF) {
        ps.p += 3;
    }

    doc = (xmlDocPtr)calloc(1, sizeof(xmlDoc));
    if (!doc) return NULL;
    doc->type = XML_DOCUMENT_NODE;

    for (;;) {
        xl_skip_space(&ps);
        if (ps.p >= ps.end) break;
        if (*ps.p != '<') {
            ps.p++;
            continue;
        }
        if (xl_starts(&ps, "<?")) {
            xl_skip_pi(&ps);
            continue;
        }
        if (xl_starts(&ps, "<!--")) {
            xl_skip_comment(&ps);
            continue;
        }
        if (xl_starts(&ps, "<!")) {
            xl_skip_decl(&ps);
            continue;
        }
        {
            xmlNodePtr root = xl_parse_element(&ps, 0);
            if (!root) break;
            doc->children = root;
            doc->last = root;
            break;
        }
    }

    if (!doc->children) {
        free(doc);
        return NULL;
    }
    return doc;
}

xmlNodePtr xmlDocGetRootElement(const xmlDoc *doc)
{
    if (!doc) return NULL;
    return doc->children;
}

xmlNodePtr xmlFirstElementChild(xmlNodePtr parent)
{
    xmlNodePtr n;
    if (!parent) return NULL;
    for (n = parent->children; n; n = n->next) {
        if (n->type == XML_ELEMENT_NODE) return n;
    }
    return NULL;
}

xmlNodePtr xmlNextElementSibling(xmlNodePtr node)
{
    xmlNodePtr n;
    if (!node) return NULL;
    for (n = node->next; n; n = n->next) {
        if (n->type == XML_ELEMENT_NODE) return n;
    }
    return NULL;
}

xmlChar *xmlGetProp(xmlNodePtr node, const xmlChar *name)
{
    xmlAttrPtr a;
    if (!node || !name) return NULL;
    for (a = node->properties; a; a = a->next) {
        if (a->name && strcmp((const char *)a->name, (const char *)name) == 0) {
            if (a->children && a->children->content) {
                return (xmlChar *)xl_strdup((const char *)a->children->content);
            }
            return (xmlChar *)xl_strdup("");
        }
    }
    return NULL;
}

static void xl_collect_text(xmlNodePtr n, char **buf, size_t *len, size_t *cap)
{
    for (; n; n = n->next) {
        if ((n->type == XML_TEXT_NODE || n->type == XML_CDATA_SECTION_NODE) && n->content) {
            size_t l = strlen((const char *)n->content);
            if (*len + l + 1 > *cap) {
                size_t nc = (*cap ? *cap * 2 : 256);
                char *nb;
                while (nc < *len + l + 1) nc *= 2;
                nb = (char *)realloc(*buf, nc);
                if (!nb) return;
                *buf = nb;
                *cap = nc;
            }
            memcpy(*buf + *len, n->content, l);
            *len += l;
            (*buf)[*len] = '\0';
        } else if (n->type == XML_ELEMENT_NODE && n->children) {
            xl_collect_text(n->children, buf, len, cap);
        }
    }
}

xmlChar *xmlNodeGetContent(xmlNodePtr cur)
{
    if (!cur) return NULL;
    if (cur->type == XML_TEXT_NODE || cur->type == XML_CDATA_SECTION_NODE) {
        return (xmlChar *)xl_strdup(cur->content ? (const char *)cur->content : "");
    }
    {
        char *buf = NULL;
        size_t len = 0;
        size_t cap = 0;
        xl_collect_text(cur->children, &buf, &len, &cap);
        if (!buf) return (xmlChar *)xl_strdup("");
        return (xmlChar *)buf;
    }
}

xmlNodePtr xmlNewNode(xmlNsPtr ns, const xmlChar *name)
{
    xmlNodePtr n = xl_new_node(XML_ELEMENT_NODE, name ? (const char *)name : "");
    if (!n) return NULL;
    n->nsDef = ns;
    return n;
}

void xmlFreeNode(xmlNodePtr cur)
{
    if (!cur) return;
    cur->next = NULL;
    cur->prev = NULL;
    xl_free_node_list(cur);
}

void xmlNodeSetContent(xmlNodePtr cur, const xmlChar *content)
{
    if (!cur) return;
    if (cur->type == XML_TEXT_NODE || cur->type == XML_CDATA_SECTION_NODE) {
        if (cur->content) free(cur->content);
        cur->content = (xmlChar *)xl_strdup(content ? (const char *)content : "");
        return;
    }
    if (cur->children) {
        xl_free_node_list(cur->children);
        cur->children = NULL;
        cur->last = NULL;
    }
    if (content) {
        xl_append_child(cur, xl_new_text(xl_strdup((const char *)content)));
    }
}

void xmlFree(void *mem)
{
    free(mem);
}

void xmlFreeDoc(xmlDocPtr cur)
{
    if (!cur) return;
    if (cur->children) xl_free_node_list(cur->children);
    free(cur);
}

void xmlCheckVersion(int version)
{
    (void)version;
}

void xmlCleanupParser(void)
{
}

int xmlStrlen(const xmlChar *str)
{
    return str ? (int)strlen((const char *)str) : 0;
}

void *xmlRealloc(void *mem, size_t size)
{
    return realloc(mem, size);
}

xmlNodePtr xmlCopyNode(const xmlNode *node, int extended)
{
    xmlNodePtr copy;
    xmlAttrPtr attr;
    xmlNodePtr child;
    if (!node)
        return NULL;
    copy = xl_new_node(node->type, (const char *)node->name);
    if (!copy)
        return NULL;
    if (node->name && !copy->name)
        goto fail;
    if (node->content && !(copy->content = (xmlChar *)xl_strdup((const char *)node->content)))
        goto fail;
    for (attr = extended ? node->properties : NULL; attr; attr = attr->next) {
        xmlAttrPtr a = calloc(1, sizeof(*a));
        if (!a)
            goto fail;
        xl_append_attr(copy, a);
        if (!(a->name = (const xmlChar *)xl_strdup((const char *)attr->name)))
            goto fail;
        if (attr->children && !(a->children = xmlCopyNode(attr->children, 1)))
            goto fail;
    }
    for (child = extended == 1 ? node->children : NULL; child; child = child->next) {
        xmlNodePtr c = xmlCopyNode(child, 1);
        if (!c)
            goto fail;
        xl_append_child(copy, c);
    }
    return copy;
fail:
    xmlFreeNode(copy);
    return NULL;
}
