#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *read_all(size_t *out_len) {
    size_t cap = 4096, len = 0;
    char *buf = malloc(cap);
    if (!buf) return NULL;
    for (;;) {
        if (len + 2048 > cap) {
            cap *= 2;
            char *nb = realloc(buf, cap);
            if (!nb) { free(buf); return NULL; }
            buf = nb;
        }
        size_t n = fread(buf + len, 1, cap - len - 1, stdin);
        len += n;
        if (n == 0) break;
    }
    buf = realloc(buf, len + 1);
    *(buf + len) = '\0';
    if (out_len) *out_len = len;
    return buf;
}

static void print_json_str(const char *s) {
    putchar('"');
    for (; *s; s++) {
        unsigned char c = (unsigned char)*s;
        if (c == '"') fputs("\\\"", stdout);
        else if (c == '\\') fputs("\\\\", stdout);
        else if (c == '\b') fputs("\\b", stdout);
        else if (c == '\f') fputs("\\f", stdout);
        else if (c == '\n') fputs("\\n", stdout);
        else if (c == '\r') fputs("\\r", stdout);
        else if (c == '\t') fputs("\\t", stdout);
        else if (c < 0x20) printf("\\u%04x", c);
        else putchar(c);
    }
    putchar('"');
}

static void print_sh_quoted(const char *s) {
    putchar('\'');
    for (; *s; s++) {
        if (*s == '\'') fputs("'\\''", stdout);
        else putchar(*s);
    }
    putchar('\'');
}

static const char *skip_ws(const char *p) {
    while (*p && isspace((unsigned char)*p)) p++;
    return p;
}

static const char *parse_str(const char *p, char **out) {
    if (*p != '"') return NULL;
    p++;
    size_t cap = 64, len = 0;
    char *s = malloc(cap);
    if (!s) return NULL;
    while (*p && *p != '"') {
        if (len + 8 > cap) {
            cap *= 2;
            char *ns = realloc(s, cap);
            if (!ns) { free(s); return NULL; }
            s = ns;
        }
        if (*p == '\\' && *(p + 1)) {
            p++;
            if (*p == 'n') *(s + len++) = '\n';
            else if (*p == 'r') *(s + len++) = '\r';
            else if (*p == 't') *(s + len++) = '\t';
            else if (*p == 'b') *(s + len++) = '\b';
            else if (*p == 'f') *(s + len++) = '\f';
            else if (*p == 'u') {
                unsigned int cp = 0;
                if (sscanf(p + 1, "%4x", &cp) == 1) {
                    p += 4;
                    if (cp < 0x80) *(s + len++) = (char)cp;
                    else *(s + len++) = '?';
                }
            } else {
                *(s + len++) = *p;
            }
            p++;
        } else {
            *(s + len++) = *p++;
        }
    }
    *(s + len) = '\0';
    if (*p == '"') p++;
    *out = s;
    return p;
}

static const char *skip_value(const char *p) {
    p = skip_ws(p);
    if (*p == '"') {
        char *tmp = NULL;
        p = parse_str(p, &tmp);
        free(tmp);
        return p;
    }
    if (*p == '{' || *p == '(' + 43) {
        char open = *p, close = (open == '{') ? '}' : (open + 2);
        int depth = 1;
        p++;
        while (*p && depth > 0) {
            if (*p == '"') {
                char *tmp = NULL;
                p = parse_str(p, &tmp);
                free(tmp);
                if (!p) return NULL;
                continue;
            }
            if (*p == open) depth++;
            else if (*p == close) depth--;
            p++;
        }
        return p;
    }
    while (*p && *p != ',' && *p != '}' && !isspace((unsigned char)*p)) p++;
    return p;
}

static int valid_key(const char *k) {
    if (!*k) return 0;
    for (; *k; k++) {
        if (!isalnum((unsigned char)*k) && *k != '_') return 0;
    }
    return 1;
}

static int cmd_load(void) {
    char *buf = read_all(NULL);
    if (!buf) return 1;
    const char *p = skip_ws(buf);
    if (*p != '{') { free(buf); return 0; }
    p = skip_ws(p + 1);
    while (*p && *p != '}') {
        char *k = NULL;
        p = parse_str(p, &k);
        if (!p) break;
        p = skip_ws(p);
        if (*p != ':') { free(k); break; }
        p = skip_ws(p + 1);
        char *val = NULL;
        if (*p == '"') {
            p = parse_str(p, &val);
        } else {
            const char *start = p;
            p = skip_value(p);
            if (p) {
                size_t n = (size_t)(p - start);
                val = malloc(n + 1);
                if (val) { memcpy(val, start, n); *(val + n) = '\0'; }
                if (val && strcmp(val, "true") == 0) strcpy(val, "1");
                else if (val && strcmp(val, "false") == 0) strcpy(val, "0");
                else if (val && strcmp(val, "null") == 0) *val = '\0';
            }
        }
        if (val && valid_key(k)) {
            printf("_JSHN_K_%s=", k);
            print_sh_quoted(val);
            putchar('\n');
        }
        free(k);
        free(val);
        if (!p) break;
        p = skip_ws(p);
        if (*p == ',') p = skip_ws(p + 1);
    }
    free(buf);
    return 0;
}

static int cmd_dump(void) {
    char *buf = read_all(NULL);
    if (!buf) return 1;
    int first = 1, depth = 0;
    putchar('{');
    char *p = buf;
    while (*p) {
        char op = *p++;
        if (op == 'O') {
            char *k = p;
            while (*p && *p != '\x1e') p++;
            if (*p) *p++ = '\0';
            if (!first) putchar(',');
            print_json_str(k);
            fputs(":{", stdout);
            first = 1;
            depth++;
        } else if (op == 'E') {
            while (*p && *p != '\x1e') p++;
            if (*p) p++;
            putchar('}');
            if (depth > 0) depth--;
            first = 0;
        } else if (op == 'S' || op == 'I' || op == 'B') {
            char *k = p;
            while (*p && *p != '\x1f') p++;
            if (*p) *p++ = '\0';
            char *v = p;
            while (*p && *p != '\x1e') p++;
            if (*p) *p++ = '\0';
            if (!first) putchar(',');
            print_json_str(k);
            putchar(':');
            if (op == 'I') {
                char *endp = NULL;
                long iv = strtol(v, &endp, 10);
                if (*v && endp && *endp == '\0') printf("%ld", iv);
                else putchar('0');
            } else if (op == 'B') {
                if (strcmp(v, "1") == 0 || strcmp(v, "true") == 0 || strcmp(v, "yes") == 0)
                    fputs("true", stdout);
                else
                    fputs("false", stdout);
            } else {
                print_json_str(v);
            }
            first = 0;
        }
    }
    while (depth-- > 0) putchar('}');
    puts("}");
    free(buf);
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) return 1;
    if (strcmp(*(argv + 1), "load") == 0) return cmd_load();
    if (strcmp(*(argv + 1), "dump") == 0) return cmd_dump();
    return 1;
}
