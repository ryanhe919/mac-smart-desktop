// Translates rustc cc-style linker invocations into direct rust-lld Darwin calls with ad-hoc codesigning.
#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char *DEFAULT_MIN_VERSION = "14.0.0"; // Default macOS deployment target version
static const char *DEFAULT_SDK_VERSION = "14.0.0"; // Default macOS SDK version for platform_version
static const int MAX_RESPONSE_DEPTH = 4; // Maximum nested @responsefile expansion depth
static const size_t MAX_RESPONSE_FILE_BYTES = 4 * 1024 * 1024; // Maximum @responsefile read size (4 MB)
static const char *ALLOWED_FRAMEWORK_DIR = "/System/Library/Frameworks"; // Only allowed macOS system framework root
static const size_t ALLOWED_FRAMEWORK_DIR_LEN = 26; // Byte length of ALLOWED_FRAMEWORK_DIR
#if defined(__aarch64__)
static const char *DEFAULT_ARCH = "arm64"; // Default host architecture on Apple Silicon
#else
static const char *DEFAULT_ARCH = "x86_64"; // Default host architecture on Intel macOS
#endif

typedef struct { char **items; size_t count; size_t cap; } ArgVec;
typedef struct { char arch[32]; char min_ver[32]; char sdk_ver[32]; ArgVec args; } LinkCfg;

// Prints a fatal linker driver error to stderr and exits immediately.
static void die(const char *msg) {
    fprintf(stderr, "sd-darwin-ld: %s\n", msg);
    exit(1);
}

// Duplicates a C string with allocation failure checking.
static char *xstrdup(const char *s) {
    char *copy = strdup(s);
    if (!copy) die("out of memory");
    return copy;
}

// Appends a string copy (or NULL terminator) to a dynamic argument vector.
static void vec_push(ArgVec *v, const char *s) {
    if (v->count == v->cap) {
        size_t next = v->cap ? v->cap * 2 : 64;
        char **buf = realloc(v->items, next * sizeof(char *));
        if (!buf) die("out of memory");
        v->items = buf;
        v->cap = next;
    }
    v->items[v->count++] = s ? xstrdup(s) : NULL;
}

// Resolves the canonical directory containing this executable.
static void resolve_bin_dir(char *out, size_t cap) {
    char raw[PATH_MAX], resolved[PATH_MAX];
    uint32_t sz = (uint32_t)sizeof(raw);
    if (_NSGetExecutablePath(raw, &sz) != 0 || !realpath(raw, resolved)) die("failed to resolve executable path");
    char *slash = strrchr(resolved, '/');
    if (!slash) die("invalid executable path");
    *slash = '\0';
    if ((size_t)snprintf(out, cap, "%s", resolved) >= cap) die("executable directory path too long");
}

// Locates rust-lld next to this driver or inside the toolchain rustlib directory.
static void find_rust_lld(const char *bin_dir, const char *arch, char *out, size_t cap) {
    const char *triple_arch = strcmp(arch, "arm64") == 0 ? "aarch64" : "x86_64";
    const char *alt_arch = strcmp(arch, "arm64") == 0 ? "x86_64" : "aarch64";
    const char *fmts[3] = {
        "%s/rust-lld",
        "%s/../lib/rustlib/%s-apple-darwin/bin/rust-lld",
        "%s/../lib/rustlib/%s-apple-darwin/bin/rust-lld",
    };
    const char *arches[3] = { NULL, triple_arch, alt_arch };
    for (int i = 0; i < 3; i++) {
        int n = arches[i] ? snprintf(out, cap, fmts[i], bin_dir, arches[i]) : snprintf(out, cap, fmts[i], bin_dir);
        if (n > 0 && (size_t)n < cap && access(out, X_OK) == 0) return;
    }
    die("unable to locate executable rust-lld in toolchain");
}

// Normalizes a macOS version string (X, X.Y, or X.Y.Z) into X.Y.Z form.
static void normalize_ver(const char *raw, char *out, size_t cap) {
    int dots = 0;
    for (const char *p = raw; *p; p++) if (*p == '.') dots++;
    if (dots == 0) snprintf(out, cap, "%s.0.0", raw);
    else if (dots == 1) snprintf(out, cap, "%s.0", raw);
    else snprintf(out, cap, "%s", raw);
}

// Returns true when a -l library is folded into macOS libSystem.
static bool is_system_lib(const char *name) {
    return strcmp(name, "System") == 0 || strcmp(name, "c") == 0 || strcmp(name, "m") == 0
        || strcmp(name, "pthread") == 0 || strcmp(name, "dl") == 0;
}

// Returns true for cc driver-only flags that ld64.lld does not accept.
static bool is_ignored_cc_flag(const char *a) {
    static const char *skip[] = {
        "-nodefaultlibs", "-nostdlib", "-nostartfiles", "-m64", "-m32", "-fPIC", "-fpic", "-fPIE",
        "-fpie", "-pie", "-no-pie", "-pthread", "-rdynamic", "-static-libgcc", "-shared-libgcc",
        "-pipe", "-v", "-Qunused-arguments", "-g", "-g0", "-g1", "-g2", "-g3", "-O", "-O0", "-O1",
        "-O2", "-O3", "-Os", "-Oz", NULL
    };
    for (int i = 0; skip[i]; i++) if (strcmp(a, skip[i]) == 0) return true;
    return strncmp(a, "--target=", 9) == 0;
}

// Validates that a -F framework search path is strictly within /System/Library/Frameworks without traversal.
static bool is_allowed_framework_path(const char *path) {
    if (!path) return false;
    if (strncmp(path, ALLOWED_FRAMEWORK_DIR, ALLOWED_FRAMEWORK_DIR_LEN) != 0) return false;
    char next = path[ALLOWED_FRAMEWORK_DIR_LEN];
    if (next != '\0' && next != '/') return false;
    return strstr(path, "..") == NULL;
}

static void handle_response_file(LinkCfg *cfg, const char *path, int depth);
static void process_args(LinkCfg *cfg, int argc, char **argv, int depth);

// Splits a comma-delimited -Wl argument and forwards ld64-compatible tokens after security filtering.
static void handle_wl(LinkCfg *cfg, const char *val, int depth) {
    char *copy = xstrdup(val);
    char *tok = copy;
    bool skip_next = false;
    bool check_next_framework = false;
    while (tok) {
        char *comma = strchr(tok, ',');
        if (comma) *comma = '\0';
        if (check_next_framework) {
            if (!is_allowed_framework_path(tok)) die("disallowed framework search path");
            vec_push(&cfg->args, "-F");
            vec_push(&cfg->args, tok);
            check_next_framework = false;
        } else if (skip_next) {
            skip_next = false;
        } else if (tok[0] == '@' && tok[1]) {
            handle_response_file(cfg, tok + 1, depth);
        } else if (strcmp(tok, "-z") == 0 || strcmp(tok, "-syslibroot") == 0 || strcmp(tok, "-isysroot") == 0) {
            skip_next = true;
        } else if (strncmp(tok, "-syslibroot", 11) == 0 || strncmp(tok, "-isysroot", 9) == 0) {
            skip_next = false;
        } else if (strcmp(tok, "-F") == 0) {
            check_next_framework = true;
        } else if (strncmp(tok, "-F", 2) == 0 && tok[2]) {
            if (!is_allowed_framework_path(tok + 2)) die("disallowed framework search path");
            vec_push(&cfg->args, tok);
        } else if (tok[0] && strcmp(tok, "--as-needed") != 0 && strcmp(tok, "--no-as-needed") != 0
                   && strcmp(tok, "--gc-sections") != 0 && strcmp(tok, "--eh-frame-hdr") != 0) {
            vec_push(&cfg->args, tok);
        }
        tok = comma ? comma + 1 : NULL;
    }
    free(copy);
    if (check_next_framework) die("disallowed framework search path");
}

// Parses a clang-style @responsefile into tokens and processes them recursively.
static void handle_response_file(LinkCfg *cfg, const char *path, int depth) {
    if (depth >= MAX_RESPONSE_DEPTH) die("response file recursion limit exceeded");
    FILE *fp = fopen(path, "rb");
    if (!fp) die("failed to open linker response file");
    if (fseek(fp, 0, SEEK_END) != 0) {
        fclose(fp);
        die("failed to seek response file");
    }
    long sz = ftell(fp);
    if (sz < 0 || (size_t)sz > MAX_RESPONSE_FILE_BYTES || fseek(fp, 0, SEEK_SET) != 0) {
        fclose(fp);
        die("response file size invalid or exceeds 4MB limit");
    }
    char *buf = malloc((size_t)sz + 1);
    if (!buf) die("out of memory");
    size_t nread = fread(buf, 1, (size_t)sz, fp);
    fclose(fp);
    buf[nread] = '\0';
    ArgVec parsed = {0};
    char *tok = malloc(nread + 1);
    if (!tok) die("out of memory");
    size_t i = 0;
    while (i < nread) {
        while (i < nread && isspace((unsigned char)buf[i])) i++;
        if (i >= nread) break;
        size_t len = 0;
        char quote = 0;
        while (i < nread && (quote || !isspace((unsigned char)buf[i]))) {
            if (buf[i] == '\\' && i + 1 < nread && quote != '\'') { tok[len++] = buf[++i]; i++; }
            else if (quote && buf[i] == quote) { quote = 0; i++; }
            else if (!quote && (buf[i] == '"' || buf[i] == '\'')) { quote = buf[i++]; }
            else { tok[len++] = buf[i++]; }
        }
        tok[len] = '\0';
        vec_push(&parsed, tok);
    }
    free(tok);
    free(buf);
    process_args(cfg, (int)parsed.count, parsed.items, depth + 1);
    for (size_t k = 0; k < parsed.count; k++) free(parsed.items[k]);
    free(parsed.items);
}

// Translates an array of cc-style arguments into ld64.lld configuration and inputs.
static void process_args(LinkCfg *cfg, int argc, char **argv, int depth) {
    for (int i = 0; i < argc; i++) {
        const char *a = argv[i];
        if (a[0] == '@' && a[1]) { handle_response_file(cfg, a + 1, depth); }
        else if (strcmp(a, "-arch") == 0 && i + 1 < argc) {
            const char *v = argv[++i];
            snprintf(cfg->arch, sizeof(cfg->arch), "%s", strcmp(v, "aarch64") == 0 ? "arm64" : v);
        } else if (strncmp(a, "-mmacosx-version-min=", 21) == 0) {
            normalize_ver(a + 21, cfg->min_ver, sizeof(cfg->min_ver));
        } else if (strncmp(a, "-mtargetos=macos", 16) == 0) {
            normalize_ver(a + 16, cfg->min_ver, sizeof(cfg->min_ver));
        } else if (strcmp(a, "-mmacosx-version-min") == 0 && i + 1 < argc) {
            normalize_ver(argv[++i], cfg->min_ver, sizeof(cfg->min_ver));
        } else if ((strcmp(a, "-o") == 0 || strcmp(a, "-L") == 0) && i + 1 < argc) {
            vec_push(&cfg->args, a);
            vec_push(&cfg->args, argv[++i]);
        } else if (strcmp(a, "-platform_version") == 0 && i + 3 < argc) {
            normalize_ver(argv[i + 2], cfg->min_ver, sizeof(cfg->min_ver));
            normalize_ver(argv[i + 3], cfg->sdk_ver, sizeof(cfg->sdk_ver));
            i += 3;
        } else if (strcmp(a, "-isysroot") == 0 || strcmp(a, "-syslibroot") == 0 || strcmp(a, "-target") == 0) {
            if (i + 1 < argc) i++;
        } else if (strncmp(a, "-Wl,", 4) == 0) { handle_wl(cfg, a + 4, depth); }
        else if (strcmp(a, "-dynamiclib") == 0 || strcmp(a, "-shared") == 0) { vec_push(&cfg->args, "-dylib"); }
        else if (strcmp(a, "-l") == 0 && i + 1 < argc) {
            const char *lib = argv[++i];
            if (!is_system_lib(lib)) { vec_push(&cfg->args, "-l"); vec_push(&cfg->args, lib); }
        } else if (strncmp(a, "-l", 2) == 0 && a[2]) {
            if (!is_system_lib(a + 2)) vec_push(&cfg->args, a);
        } else if (strcmp(a, "-F") == 0) {
            if (i + 1 >= argc || !is_allowed_framework_path(argv[++i])) die("disallowed framework search path");
            vec_push(&cfg->args, "-F");
            vec_push(&cfg->args, argv[i]);
        } else if (strncmp(a, "-F", 2) == 0 && a[2]) {
            if (!is_allowed_framework_path(a + 2)) die("disallowed framework search path");
            vec_push(&cfg->args, a);
        } else if (!is_ignored_cc_flag(a)) { vec_push(&cfg->args, a); }
    }
}

// Entrypoint that resolves portable toolchain paths and executes rust-lld in-place.
int main(int argc, char **argv) {
    char bin_dir[PATH_MAX], lld_path[PATH_MAX], sdk_root[PATH_MAX], sdk_lib[PATH_MAX];
    LinkCfg cfg = {0};
    snprintf(cfg.arch, sizeof(cfg.arch), "%s", DEFAULT_ARCH);
    snprintf(cfg.min_ver, sizeof(cfg.min_ver), "%s", DEFAULT_MIN_VERSION);
    snprintf(cfg.sdk_ver, sizeof(cfg.sdk_ver), "%s", DEFAULT_SDK_VERSION);
    resolve_bin_dir(bin_dir, sizeof(bin_dir));
    process_args(&cfg, argc - 1, argv + 1, 0);
    find_rust_lld(bin_dir, cfg.arch, lld_path, sizeof(lld_path));
    if ((size_t)snprintf(sdk_root, sizeof(sdk_root), "%s/../sdk-stub", bin_dir) >= sizeof(sdk_root)
        || (size_t)snprintf(sdk_lib, sizeof(sdk_lib), "%s/usr/lib", sdk_root) >= sizeof(sdk_lib)) {
        die("sdk-stub path too long");
    }
    ArgVec out = {0};
    vec_push(&out, lld_path);
    vec_push(&out, "-flavor");
    vec_push(&out, "darwin");
    vec_push(&out, "-arch");
    vec_push(&out, cfg.arch);
    vec_push(&out, "-platform_version");
    vec_push(&out, "macos");
    vec_push(&out, cfg.min_ver);
    vec_push(&out, cfg.sdk_ver);
    vec_push(&out, "-syslibroot");
    vec_push(&out, sdk_root);
    vec_push(&out, "-L");
    vec_push(&out, sdk_lib);
    if (strcmp(cfg.arch, "arm64") == 0) vec_push(&out, "-adhoc_codesign");
    for (size_t i = 0; i < cfg.args.count; i++) vec_push(&out, cfg.args.items[i]);
    vec_push(&out, "-lSystem");
    vec_push(&out, NULL);
    execv(lld_path, out.items);
    fprintf(stderr, "sd-darwin-ld: execv(%s) failed: %s\n", lld_path, strerror(errno));
    return 127;
}
