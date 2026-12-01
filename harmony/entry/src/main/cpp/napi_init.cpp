#include "napi/native_api.h"
#include <dlfcn.h>
#include <cstring>
#include <string>
#include <vector>

typedef long long (*FnConnect)(const char *, unsigned short, const char *, const char *, unsigned int, unsigned int);
typedef int (*FnWrite)(long long, const unsigned char *, unsigned long);
typedef int (*FnRead)(long long, unsigned char *, unsigned long);
typedef int (*FnResize)(long long, unsigned int, unsigned int);
typedef int (*FnState)(long long);
typedef int (*FnLastError)(long long, unsigned char *, unsigned long);
typedef void (*FnClose)(long long);
typedef int (*FnSftpPath)(const char *, unsigned short, const char *, const char *, const char *);
typedef int (*FnSftpRemove)(const char *, unsigned short, const char *, const char *, const char *, int);
typedef int (*FnSftpWrite)(const char *, unsigned short, const char *, const char *, const char *,
                           const unsigned char *, unsigned long);
typedef int (*FnSftpRename)(const char *, unsigned short, const char *, const char *, const char *, const char *);
typedef int (*FnSftpResult)(unsigned char *, unsigned long);
typedef int (*FnSftpLastError)(unsigned char *, unsigned long);

static FnSftpPath g_sftpList = nullptr;
static FnSftpPath g_sftpRead = nullptr;
static FnSftpRemove g_sftpRemove = nullptr;
static FnSftpPath g_sftpMkdir = nullptr;
static FnSftpWrite g_sftpWrite = nullptr;
static FnSftpRename g_sftpRename = nullptr;
static FnSftpResult g_sftpResult = nullptr;
static FnSftpLastError g_sftpLastError = nullptr;
static FnSftpPath g_sshExec = nullptr;
typedef long long (*FnSessionOpen)(const char *, unsigned short, const char *, const char *);
typedef int (*FnSessionExec)(long long, const char *);
typedef void (*FnSessionClose)(long long);
static FnSessionOpen g_sessionOpen = nullptr;
static FnSessionExec g_sessionExec = nullptr;
static FnSessionClose g_sessionClose = nullptr;
typedef int (*FnSftpSList)(long long, const char *);
typedef int (*FnSftpSRemove)(long long, const char *, int);
typedef long long (*FnOpenAsync)(const char *, unsigned short, const char *, const char *);
typedef long long (*FnExecAsync)(long long, const char *);
typedef int (*FnAsyncState)(long long);
typedef long long (*FnAsyncSid)(long long);
typedef int (*FnAsyncResult)(long long, unsigned char *, unsigned long);
typedef int (*FnAsyncError)(long long, unsigned char *, unsigned long);
static FnOpenAsync g_openAsync = nullptr;
static FnExecAsync g_execAsync = nullptr;
static FnAsyncState g_asyncState = nullptr;
static FnAsyncSid g_asyncSid = nullptr;
static FnAsyncResult g_asyncResult = nullptr;
static FnAsyncError g_asyncError = nullptr;

static FnSftpSList g_sftpListS = nullptr;
static FnSftpSList g_sftpReadS = nullptr;
static FnSftpSRemove g_sftpRemoveS = nullptr;
static FnSftpSList g_sftpMkdirS = nullptr;

typedef long long (*FnVncOpen)(long long, const char *, unsigned short, const char *, int);
typedef int (*FnVncState)(long long);
typedef int (*FnVncError)(long long, unsigned char *, unsigned long);
typedef int (*FnVncSize)(long long);
typedef int (*FnVncFrame)(long long, unsigned char *, unsigned long);
typedef int (*FnVncPointer)(long long, unsigned short, unsigned short, unsigned char);
typedef int (*FnVncKey)(long long, unsigned int, int);
typedef int (*FnVncText)(long long, const char *);
typedef int (*FnVncWheel)(long long, unsigned short, unsigned short, short, short);
typedef int (*FnVncSimple)(long long);
typedef void (*FnVncClose)(long long);
typedef int (*FnVncLastError)(unsigned char *, unsigned long);
static FnVncOpen g_vncOpen = nullptr;
static FnVncState g_vncState = nullptr;
static FnVncError g_vncError = nullptr;
static FnVncSize g_vncWidth = nullptr;
static FnVncSize g_vncHeight = nullptr;
static FnVncFrame g_vncFrame = nullptr;
static FnVncPointer g_vncPointer = nullptr;
static FnVncKey g_vncKey = nullptr;
static FnVncText g_vncText = nullptr;
static FnVncWheel g_vncWheel = nullptr;
static FnVncSimple g_vncRefresh = nullptr;
static FnVncClose g_vncClose = nullptr;
static FnVncLastError g_vncLastError = nullptr;
typedef long long (*FnRdpOpen)(long long, const char *, unsigned short, const char *, const char *,
                               const char *, unsigned int, unsigned int, unsigned int);
typedef int (*FnRdpState)(long long);
typedef int (*FnRdpError)(long long, unsigned char *, unsigned long);
typedef int (*FnRdpSize)(long long);
typedef int (*FnRdpFrame)(long long, unsigned char *, unsigned long);
typedef int (*FnRdpPointer)(long long, unsigned short, unsigned short, unsigned char);
typedef int (*FnRdpKey)(long long, unsigned int, int);
typedef int (*FnRdpText)(long long, const char *);
typedef int (*FnRdpWheel)(long long, unsigned short, unsigned short, short, short);
typedef void (*FnRdpClose)(long long);
typedef int (*FnRdpLastError)(unsigned char *, unsigned long);
static FnRdpOpen g_rdpOpen = nullptr;
static FnRdpState g_rdpState = nullptr;
static FnRdpError g_rdpError = nullptr;
static FnRdpSize g_rdpWidth = nullptr;
static FnRdpSize g_rdpHeight = nullptr;
static FnRdpFrame g_rdpFrame = nullptr;
static FnRdpPointer g_rdpPointer = nullptr;
static FnRdpKey g_rdpKey = nullptr;
static FnRdpText g_rdpText = nullptr;
static FnRdpWheel g_rdpWheel = nullptr;
static FnRdpClose g_rdpClose = nullptr;
static FnRdpLastError g_rdpLastError = nullptr;

typedef long long (*FnFwdStart)(long long, int, const char *, unsigned short, const char *,
                                unsigned short);
typedef int (*FnFwdState)(long long);
typedef int (*FnFwdError)(long long, unsigned char *, unsigned long);
typedef void (*FnFwdStop)(long long);
typedef int (*FnFwdLastError)(unsigned char *, unsigned long);
static FnFwdStart g_fwdStart = nullptr;
static FnFwdState g_fwdState = nullptr;
static FnFwdError g_fwdError = nullptr;
static FnFwdStop g_fwdStop = nullptr;
static FnFwdLastError g_fwdLastError = nullptr;

static void *g_lib = nullptr;
static FnConnect g_connect = nullptr;
static FnWrite g_write = nullptr;
static FnRead g_read = nullptr;
static FnResize g_resize = nullptr;
static FnState g_state = nullptr;
static FnLastError g_lastError = nullptr;
static FnClose g_close = nullptr;

static bool EnsureLib()
{
    if (g_lib != nullptr) {
        return true;
    }
    g_lib = dlopen("libsbm_ssh.so", RTLD_NOW);
    if (g_lib == nullptr) {
        return false;
    }
    g_connect = reinterpret_cast<FnConnect>(dlsym(g_lib, "sbm_ssh_connect"));
    g_write = reinterpret_cast<FnWrite>(dlsym(g_lib, "sbm_ssh_write"));
    g_read = reinterpret_cast<FnRead>(dlsym(g_lib, "sbm_ssh_read"));
    g_resize = reinterpret_cast<FnResize>(dlsym(g_lib, "sbm_ssh_resize"));
    g_state = reinterpret_cast<FnState>(dlsym(g_lib, "sbm_ssh_state"));
    g_lastError = reinterpret_cast<FnLastError>(dlsym(g_lib, "sbm_ssh_last_error"));
    g_close = reinterpret_cast<FnClose>(dlsym(g_lib, "sbm_ssh_close"));
    g_sftpList = reinterpret_cast<FnSftpPath>(dlsym(g_lib, "sbm_sftp_list"));
    g_sftpRead = reinterpret_cast<FnSftpPath>(dlsym(g_lib, "sbm_sftp_read"));
    g_sftpRemove = reinterpret_cast<FnSftpRemove>(dlsym(g_lib, "sbm_sftp_remove"));
    g_sftpMkdir = reinterpret_cast<FnSftpPath>(dlsym(g_lib, "sbm_sftp_mkdir"));
    g_sftpWrite = reinterpret_cast<FnSftpWrite>(dlsym(g_lib, "sbm_sftp_write"));
    g_sftpRename = reinterpret_cast<FnSftpRename>(dlsym(g_lib, "sbm_sftp_rename"));
    g_sftpResult = reinterpret_cast<FnSftpResult>(dlsym(g_lib, "sbm_sftp_result"));
    g_sftpLastError = reinterpret_cast<FnSftpLastError>(dlsym(g_lib, "sbm_sftp_last_error"));
    g_sshExec = reinterpret_cast<FnSftpPath>(dlsym(g_lib, "sbm_ssh_exec"));
    g_sessionOpen = reinterpret_cast<FnSessionOpen>(dlsym(g_lib, "sbm_ssh_session_open"));
    g_sessionExec = reinterpret_cast<FnSessionExec>(dlsym(g_lib, "sbm_ssh_session_exec"));
    g_sessionClose = reinterpret_cast<FnSessionClose>(dlsym(g_lib, "sbm_ssh_session_close"));
    g_sftpListS = reinterpret_cast<FnSftpSList>(dlsym(g_lib, "sbm_sftp_list_s"));
    g_sftpReadS = reinterpret_cast<FnSftpSList>(dlsym(g_lib, "sbm_sftp_read_s"));
    g_sftpRemoveS = reinterpret_cast<FnSftpSRemove>(dlsym(g_lib, "sbm_sftp_remove_s"));
    g_sftpMkdirS = reinterpret_cast<FnSftpSList>(dlsym(g_lib, "sbm_sftp_mkdir_s"));
    g_openAsync = reinterpret_cast<FnOpenAsync>(dlsym(g_lib, "sbm_ssh_open_async"));
    g_execAsync = reinterpret_cast<FnExecAsync>(dlsym(g_lib, "sbm_ssh_exec_async"));
    g_asyncState = reinterpret_cast<FnAsyncState>(dlsym(g_lib, "sbm_ssh_async_state"));
    g_asyncSid = reinterpret_cast<FnAsyncSid>(dlsym(g_lib, "sbm_ssh_async_sid"));
    g_asyncResult = reinterpret_cast<FnAsyncResult>(dlsym(g_lib, "sbm_ssh_async_result"));
    g_asyncError = reinterpret_cast<FnAsyncError>(dlsym(g_lib, "sbm_ssh_async_error"));
    g_vncOpen = reinterpret_cast<FnVncOpen>(dlsym(g_lib, "sbm_vnc_open"));
    g_vncState = reinterpret_cast<FnVncState>(dlsym(g_lib, "sbm_vnc_state"));
    g_vncError = reinterpret_cast<FnVncError>(dlsym(g_lib, "sbm_vnc_error"));
    g_vncWidth = reinterpret_cast<FnVncSize>(dlsym(g_lib, "sbm_vnc_width"));
    g_vncHeight = reinterpret_cast<FnVncSize>(dlsym(g_lib, "sbm_vnc_height"));
    g_vncFrame = reinterpret_cast<FnVncFrame>(dlsym(g_lib, "sbm_vnc_frame"));
    g_vncPointer = reinterpret_cast<FnVncPointer>(dlsym(g_lib, "sbm_vnc_pointer"));
    g_vncKey = reinterpret_cast<FnVncKey>(dlsym(g_lib, "sbm_vnc_key"));
    g_vncText = reinterpret_cast<FnVncText>(dlsym(g_lib, "sbm_vnc_text"));
    g_vncWheel = reinterpret_cast<FnVncWheel>(dlsym(g_lib, "sbm_vnc_wheel"));
    g_vncRefresh = reinterpret_cast<FnVncSimple>(dlsym(g_lib, "sbm_vnc_refresh"));
    g_vncClose = reinterpret_cast<FnVncClose>(dlsym(g_lib, "sbm_vnc_close"));
    g_vncLastError = reinterpret_cast<FnVncLastError>(dlsym(g_lib, "sbm_vnc_last_error"));
    g_rdpOpen = reinterpret_cast<FnRdpOpen>(dlsym(g_lib, "sbm_rdp_open"));
    g_rdpState = reinterpret_cast<FnRdpState>(dlsym(g_lib, "sbm_rdp_state"));
    g_rdpError = reinterpret_cast<FnRdpError>(dlsym(g_lib, "sbm_rdp_error"));
    g_rdpWidth = reinterpret_cast<FnRdpSize>(dlsym(g_lib, "sbm_rdp_width"));
    g_rdpHeight = reinterpret_cast<FnRdpSize>(dlsym(g_lib, "sbm_rdp_height"));
    g_rdpFrame = reinterpret_cast<FnRdpFrame>(dlsym(g_lib, "sbm_rdp_frame"));
    g_rdpPointer = reinterpret_cast<FnRdpPointer>(dlsym(g_lib, "sbm_rdp_pointer"));
    g_rdpKey = reinterpret_cast<FnRdpKey>(dlsym(g_lib, "sbm_rdp_key"));
    g_rdpText = reinterpret_cast<FnRdpText>(dlsym(g_lib, "sbm_rdp_text"));
    g_rdpWheel = reinterpret_cast<FnRdpWheel>(dlsym(g_lib, "sbm_rdp_wheel"));
    g_rdpClose = reinterpret_cast<FnRdpClose>(dlsym(g_lib, "sbm_rdp_close"));
    g_rdpLastError = reinterpret_cast<FnRdpLastError>(dlsym(g_lib, "sbm_rdp_last_error"));
    g_fwdStart = reinterpret_cast<FnFwdStart>(dlsym(g_lib, "sbm_fwd_start"));
    g_fwdState = reinterpret_cast<FnFwdState>(dlsym(g_lib, "sbm_fwd_state"));
    g_fwdError = reinterpret_cast<FnFwdError>(dlsym(g_lib, "sbm_fwd_error"));
    g_fwdStop = reinterpret_cast<FnFwdStop>(dlsym(g_lib, "sbm_fwd_stop"));
    g_fwdLastError = reinterpret_cast<FnFwdLastError>(dlsym(g_lib, "sbm_fwd_last_error"));
    return g_connect && g_write && g_read && g_resize && g_state && g_lastError && g_close;
}

static const char *KERNEL_MISSING_MSG =
    "SSH 内核未就绪：未找到 libsbm_ssh.so。请先在具备 Rust 环境的主机执行 "
    "scripts/build_rust_ohos.ps1，重新打包后再试。";

static std::string GetStringArg(napi_env env, napi_value value)
{
    size_t len = 0;
    napi_get_value_string_utf8(env, value, nullptr, 0, &len);
    std::string s;
    s.resize(len + 1);
    size_t written = 0;
    napi_get_value_string_utf8(env, value, &s[0], len + 1, &written);
    s.resize(written);
    return s;
}

static int64_t GetIntArg(napi_env env, napi_value value)
{
    int64_t v = 0;
    napi_get_value_int64(env, value, &v);
    return v;
}

static const char BASE64_CHARS[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static std::string Base64Encode(const unsigned char *data, int len)
{
    std::string out;
    out.reserve(((len + 2) / 3) * 4);
    int i = 0;
    while (i + 2 < len) {
        unsigned int n = (data[i] << 16) | (data[i + 1] << 8) | data[i + 2];
        out.push_back(BASE64_CHARS[(n >> 18) & 63]);
        out.push_back(BASE64_CHARS[(n >> 12) & 63]);
        out.push_back(BASE64_CHARS[(n >> 6) & 63]);
        out.push_back(BASE64_CHARS[n & 63]);
        i += 3;
    }
    if (i < len) {
        unsigned int n = data[i] << 16;
        if (i + 1 < len) {
            n |= data[i + 1] << 8;
        }
        out.push_back(BASE64_CHARS[(n >> 18) & 63]);
        out.push_back(BASE64_CHARS[(n >> 12) & 63]);
        out.push_back(i + 1 < len ? BASE64_CHARS[(n >> 6) & 63] : '=');
        out.push_back('=');
    }
    return out;
}

static napi_value Connect(napi_env env, napi_callback_info info)
{
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (!EnsureLib()) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    int cols = static_cast<int>(GetIntArg(env, args[4]));
    int rows = static_cast<int>(GetIntArg(env, args[5]));

    long long id = g_connect(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(),
                             static_cast<unsigned int>(cols), static_cast<unsigned int>(rows));
    if (id < 0) {
        napi_throw_error(env, "SSH_CONNECT_FAILED", "会话创建失败：请检查地址、端口与凭据");
        return nullptr;
    }
    napi_value result = nullptr;
    napi_create_int64(env, id, &result);
    return result;
}

static napi_value Write(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib()) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    long long id = GetIntArg(env, args[0]);
    std::string text = GetStringArg(env, args[1]);
    int rc = g_write(id, reinterpret_cast<const unsigned char *>(text.data()), text.size());
    napi_get_boolean(env, rc == 0, &result);
    return result;
}

static napi_value ReadBase64(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib()) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    long long id = GetIntArg(env, args[0]);
    int maxLen = static_cast<int>(GetIntArg(env, args[1]));
    if (maxLen <= 0 || maxLen > 262144) {
        maxLen = 65536;
    }
    unsigned char *buf = new unsigned char[maxLen];
    int n = g_read(id, buf, static_cast<unsigned long>(maxLen));
    std::string encoded = (n > 0) ? Base64Encode(buf, n) : std::string();
    delete[] buf;
    napi_create_string_utf8(env, encoded.c_str(), encoded.size(), &result);
    return result;
}

static napi_value Resize(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib()) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    long long id = GetIntArg(env, args[0]);
    int cols = static_cast<int>(GetIntArg(env, args[1]));
    int rows = static_cast<int>(GetIntArg(env, args[2]));
    int rc = g_resize(id, static_cast<unsigned int>(cols), static_cast<unsigned int>(rows));
    napi_get_boolean(env, rc == 0, &result);
    return result;
}

static napi_value State(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    int st = 6;
    if (EnsureLib()) {
        st = g_state(GetIntArg(env, args[0]));
    }
    napi_create_int32(env, st, &result);
    return result;
}

static napi_value LastError(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib()) {
        napi_create_string_utf8(env, KERNEL_MISSING_MSG, NAPI_AUTO_LENGTH, &result);
        return result;
    }
    char buf[512] = {0};
    g_lastError(GetIntArg(env, args[0]), reinterpret_cast<unsigned char *>(buf), sizeof(buf));
    napi_create_string_utf8(env, buf, NAPI_AUTO_LENGTH, &result);
    return result;
}

static napi_value Close(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (EnsureLib()) {
        g_close(GetIntArg(env, args[0]));
    }
    return nullptr;
}

static std::string SftpTakeResult(int n)
{
    if (n <= 0 || g_sftpResult == nullptr) {
        return std::string();
    }
    std::vector<unsigned char> buf(static_cast<size_t>(n));
    int got = g_sftpResult(buf.data(), static_cast<unsigned long>(n));
    if (got <= 0) {
        return std::string();
    }
    return std::string(reinterpret_cast<char *>(buf.data()), static_cast<size_t>(got));
}

static std::string SftpError()
{
    if (g_sftpLastError == nullptr) {
        return "SFTP 内核未就绪";
    }
    char buf[512] = {0};
    g_sftpLastError(reinterpret_cast<unsigned char *>(buf), sizeof(buf));
    return std::string(buf);
}

static napi_value SftpList(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (!EnsureLib() || g_sftpList == nullptr) {
        napi_throw_error(env, "SFTP_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string path = GetStringArg(env, args[4]);
    int rc = g_sftpList(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(), path.c_str());
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_LIST_FAILED", err.c_str());
        return nullptr;
    }
    std::string json = SftpTakeResult(4 * 1024 * 1024);
    napi_value result = nullptr;
    napi_create_string_utf8(env, json.c_str(), json.size(), &result);
    return result;
}

static napi_value SftpRead(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (!EnsureLib() || g_sftpRead == nullptr) {
        napi_throw_error(env, "SFTP_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string path = GetStringArg(env, args[4]);
    int rc = g_sftpRead(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(), path.c_str());
    napi_value result = nullptr;
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_READ_FAILED", err.c_str());
        return nullptr;
    }
    std::vector<unsigned char> buf(4 * 1024 * 1024);
    int got = g_sftpResult(buf.data(), static_cast<unsigned long>(buf.size()));
    std::string encoded = got > 0 ? Base64Encode(buf.data(), got) : std::string();
    napi_create_string_utf8(env, encoded.c_str(), encoded.size(), &result);
    return result;
}

static napi_value SftpRemove(napi_env env, napi_callback_info info)
{
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpRemove == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string path = GetStringArg(env, args[4]);
    int isDir = static_cast<int>(GetIntArg(env, args[5]));
    int rc = g_sftpRemove(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(),
                          path.c_str(), isDir);
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_REMOVE_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SftpMkdir(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpMkdir == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string path = GetStringArg(env, args[4]);
    int rc = g_sftpMkdir(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(), path.c_str());
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_MKDIR_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SftpWrite(napi_env env, napi_callback_info info)
{
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpWrite == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string path = GetStringArg(env, args[4]);
    void *data = nullptr;
    size_t len = 0;
    bool isBuffer = false;
    napi_is_arraybuffer(env, args[5], &isBuffer);
    if (isBuffer) {
        napi_get_arraybuffer_info(env, args[5], &data, &len);
    }
    int rc = g_sftpWrite(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(),
                         path.c_str(), reinterpret_cast<const unsigned char *>(data),
                         static_cast<unsigned long>(len));
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_WRITE_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SftpRename(napi_env env, napi_callback_info info)
{
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpRename == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string oldPath = GetStringArg(env, args[4]);
    std::string newPath = GetStringArg(env, args[5]);
    int rc = g_sftpRename(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(),
                          oldPath.c_str(), newPath.c_str());
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_RENAME_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SshExec(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (!EnsureLib() || g_sshExec == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    std::string cmd = GetStringArg(env, args[4]);
    int rc = g_sshExec(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str(), cmd.c_str());
    napi_value result = nullptr;
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SSH_EXEC_FAILED", err.c_str());
        return nullptr;
    }
    std::string out = SftpTakeResult(256 * 1024);
    napi_create_string_utf8(env, out.c_str(), out.size(), &result);
    return result;
}

static napi_value SessionOpen(napi_env env, napi_callback_info info)
{
    size_t argc = 4;
    napi_value args[4] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sessionOpen == nullptr) {
        napi_create_int64(env, -1, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    long long id = g_sessionOpen(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str());
    napi_create_int64(env, id, &result);
    return result;
}

static napi_value SessionExec(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sessionExec == nullptr) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    long long id = GetIntArg(env, args[0]);
    std::string cmd = GetStringArg(env, args[1]);
    int rc = g_sessionExec(id, cmd.c_str());
    if (rc != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SSH_SESSION_EXEC_FAILED", err.c_str());
        return nullptr;
    }
    std::string out = SftpTakeResult(256 * 1024);
    napi_create_string_utf8(env, out.c_str(), out.size(), &result);
    return result;
}

static napi_value OpenAsync(napi_env env, napi_callback_info info)
{
    size_t argc = 4;
    napi_value args[4] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_openAsync == nullptr) {
        napi_create_int64(env, -1, &result);
        return result;
    }
    std::string host = GetStringArg(env, args[0]);
    int port = static_cast<int>(GetIntArg(env, args[1]));
    std::string user = GetStringArg(env, args[2]);
    std::string pwd = GetStringArg(env, args[3]);
    long long req = g_openAsync(host.c_str(), static_cast<unsigned short>(port), user.c_str(), pwd.c_str());
    napi_create_int64(env, req, &result);
    return result;
}

static napi_value AsyncState(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    int st = -1;
    if (EnsureLib() && g_asyncState != nullptr) {
        st = g_asyncState(GetIntArg(env, args[0]));
    }
    napi_create_int32(env, st, &result);
    return result;
}

static napi_value AsyncSid(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    long long sid = -1;
    if (EnsureLib() && g_asyncSid != nullptr) {
        sid = g_asyncSid(GetIntArg(env, args[0]));
    }
    napi_create_int64(env, sid, &result);
    return result;
}

static napi_value AsyncError(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_asyncError == nullptr) {
        napi_create_string_utf8(env, "内核未就绪", NAPI_AUTO_LENGTH, &result);
        return result;
    }
    char buf[512] = {0};
    g_asyncError(GetIntArg(env, args[0]), reinterpret_cast<unsigned char *>(buf), sizeof(buf));
    napi_create_string_utf8(env, buf, NAPI_AUTO_LENGTH, &result);
    return result;
}

static napi_value ExecAsync(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_execAsync == nullptr) {
        napi_create_int64(env, -1, &result);
        return result;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string cmd = GetStringArg(env, args[1]);
    long long req = g_execAsync(sid, cmd.c_str());
    napi_create_int64(env, req, &result);
    return result;
}

static napi_value ExecResult(napi_env env, napi_callback_info info)
{
    napi_value result = nullptr;
    if (!EnsureLib()) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    std::string out = SftpTakeResult(256 * 1024);
    napi_create_string_utf8(env, out.c_str(), out.size(), &result);
    return result;
}

static napi_value AsyncResult(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_asyncResult == nullptr) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    std::vector<unsigned char> buf(256 * 1024);
    int got = g_asyncResult(GetIntArg(env, args[0]), buf.data(), static_cast<unsigned long>(buf.size()));
    std::string out(reinterpret_cast<char *>(buf.data()), got > 0 ? static_cast<size_t>(got) : 0);
    napi_create_string_utf8(env, out.c_str(), out.size(), &result);
    return result;
}

static napi_value SftpListS(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (!EnsureLib() || g_sftpListS == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string path = GetStringArg(env, args[1]);
    if (g_sftpListS(sid, path.c_str()) != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_LIST_FAILED", err.c_str());
        return nullptr;
    }
    std::string json = SftpTakeResult(4 * 1024 * 1024);
    napi_value result = nullptr;
    napi_create_string_utf8(env, json.c_str(), json.size(), &result);
    return result;
}

static napi_value SftpReadS(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpReadS == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string path = GetStringArg(env, args[1]);
    if (g_sftpReadS(sid, path.c_str()) != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_READ_FAILED", err.c_str());
        return nullptr;
    }
    std::vector<unsigned char> buf(4 * 1024 * 1024);
    int got = g_sftpResult(buf.data(), static_cast<unsigned long>(buf.size()));
    std::string encoded = got > 0 ? Base64Encode(buf.data(), got) : std::string();
    napi_create_string_utf8(env, encoded.c_str(), encoded.size(), &result);
    return result;
}

static napi_value SftpRemoveS(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpRemoveS == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string path = GetStringArg(env, args[1]);
    int isDir = static_cast<int>(GetIntArg(env, args[2]));
    if (g_sftpRemoveS(sid, path.c_str(), isDir) != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_REMOVE_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SftpMkdirS(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_sftpMkdirS == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string path = GetStringArg(env, args[1]);
    if (g_sftpMkdirS(sid, path.c_str()) != 0) {
        std::string err = SftpError();
        napi_throw_error(env, "SFTP_MKDIR_FAILED", err.c_str());
        return nullptr;
    }
    napi_get_boolean(env, true, &result);
    return result;
}

static napi_value SessionClose(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (EnsureLib() && g_sessionClose != nullptr) {
        g_sessionClose(GetIntArg(env, args[0]));
    }
    return nullptr;
}

static napi_value SftpLastError(napi_env env, napi_callback_info info)
{
    napi_value result = nullptr;
    std::string err = SftpError();
    napi_create_string_utf8(env, err.c_str(), err.size(), &result);
    return result;
}

static std::string VncLastErrorStr()
{
    if (g_vncLastError == nullptr) {
        return std::string();
    }
    std::vector<unsigned char> buf(1024);
    int got = g_vncLastError(buf.data(), static_cast<unsigned long>(buf.size()));
    return got > 0 ? std::string(reinterpret_cast<char *>(buf.data()), got) : std::string();
}

static napi_value VncOpen(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncOpen == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string host = GetStringArg(env, args[1]);
    int port = static_cast<int>(GetIntArg(env, args[2]));
    std::string password = GetStringArg(env, args[3]);
    bool shared = true;
    napi_get_value_bool(env, args[4], &shared);
    long long id = g_vncOpen(sid, host.c_str(), static_cast<unsigned short>(port),
                             password.c_str(), shared ? 1 : 0);
    if (id < 0) {
        std::string err = VncLastErrorStr();
        napi_throw_error(env, "VNC_OPEN_FAILED", err.c_str());
        return nullptr;
    }
    napi_create_int64(env, id, &result);
    return result;
}

static napi_value VncState(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncState == nullptr) {
        napi_create_int32(env, -1, &result);
        return result;
    }
    napi_create_int32(env, g_vncState(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value VncError(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncError == nullptr) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    std::vector<unsigned char> buf(1024);
    int got = g_vncError(GetIntArg(env, args[0]), buf.data(),
                         static_cast<unsigned long>(buf.size()));
    napi_create_string_utf8(env, got > 0 ? reinterpret_cast<char *>(buf.data()) : "", got > 0 ? got : 0,
                            &result);
    return result;
}

static napi_value VncWidth(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncWidth == nullptr) {
        napi_create_int32(env, 0, &result);
        return result;
    }
    napi_create_int32(env, g_vncWidth(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value VncHeight(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncHeight == nullptr) {
        napi_create_int32(env, 0, &result);
        return result;
    }
    napi_create_int32(env, g_vncHeight(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value VncFrame(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncFrame == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    bool isBuffer = false;
    napi_is_arraybuffer(env, args[1], &isBuffer);
    if (!isBuffer) {
        napi_throw_error(env, "VNC_FRAME_ARG", "vncFrame expects an ArrayBuffer");
        return nullptr;
    }
    void *data = nullptr;
    size_t len = 0;
    napi_get_arraybuffer_info(env, args[1], &data, &len);
    int got = g_vncFrame(GetIntArg(env, args[0]), static_cast<unsigned char *>(data),
                         static_cast<unsigned long>(len));
    napi_create_int32(env, got, &result);
    return result;
}

static napi_value VncPointer(napi_env env, napi_callback_info info)
{
    size_t argc = 4;
    napi_value args[4] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncPointer == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    int ok = g_vncPointer(GetIntArg(env, args[0]),
                          static_cast<unsigned short>(GetIntArg(env, args[1])),
                          static_cast<unsigned short>(GetIntArg(env, args[2])),
                          static_cast<unsigned char>(GetIntArg(env, args[3])));
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value VncKey(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncKey == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    bool down = true;
    napi_get_value_bool(env, args[2], &down);
    int ok = g_vncKey(GetIntArg(env, args[0]),
                      static_cast<unsigned int>(GetIntArg(env, args[1])), down ? 1 : 0);
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value VncText(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncText == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string text = GetStringArg(env, args[1]);
    int ok = g_vncText(GetIntArg(env, args[0]), text.c_str());
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value VncWheel(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncWheel == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    int ok = g_vncWheel(GetIntArg(env, args[0]),
                        static_cast<unsigned short>(GetIntArg(env, args[1])),
                        static_cast<unsigned short>(GetIntArg(env, args[2])),
                        static_cast<short>(GetIntArg(env, args[3])),
                        static_cast<short>(GetIntArg(env, args[4])));
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value VncRefresh(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_vncRefresh == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    int ok = g_vncRefresh(GetIntArg(env, args[0]));
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value VncClose(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (EnsureLib() && g_vncClose != nullptr) {
        g_vncClose(GetIntArg(env, args[0]));
    }
    return nullptr;
}

static std::string RdpLastErrorStr()
{
    if (g_rdpLastError == nullptr) {
        return std::string();
    }
    std::vector<unsigned char> buf(1024);
    int got = g_rdpLastError(buf.data(), static_cast<unsigned long>(buf.size()));
    return got > 0 ? std::string(reinterpret_cast<char *>(buf.data()), got) : std::string();
}

static napi_value RdpOpen(napi_env env, napi_callback_info info)
{
    size_t argc = 9;
    napi_value args[9] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpOpen == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    long long sid = GetIntArg(env, args[0]);
    std::string host = GetStringArg(env, args[1]);
    int port = static_cast<int>(GetIntArg(env, args[2]));
    std::string username = GetStringArg(env, args[3]);
    std::string domain = GetStringArg(env, args[4]);
    std::string password = GetStringArg(env, args[5]);
    int width = static_cast<int>(GetIntArg(env, args[6]));
    int height = static_cast<int>(GetIntArg(env, args[7]));
    int scale = static_cast<int>(GetIntArg(env, args[8]));
    long long id = g_rdpOpen(sid, host.c_str(), static_cast<unsigned short>(port), username.c_str(),
                             domain.c_str(), password.c_str(), static_cast<unsigned int>(width),
                             static_cast<unsigned int>(height), static_cast<unsigned int>(scale));
    if (id < 0) {
        std::string err = RdpLastErrorStr();
        napi_throw_error(env, "RDP_OPEN_FAILED", err.c_str());
        return nullptr;
    }
    napi_create_int64(env, id, &result);
    return result;
}

static napi_value RdpState(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpState == nullptr) {
        napi_create_int32(env, -1, &result);
        return result;
    }
    napi_create_int32(env, g_rdpState(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value RdpError(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpError == nullptr) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    std::vector<unsigned char> buf(1024);
    int got = g_rdpError(GetIntArg(env, args[0]), buf.data(), static_cast<unsigned long>(buf.size()));
    napi_create_string_utf8(env, got > 0 ? reinterpret_cast<char *>(buf.data()) : "",
                            got > 0 ? got : 0, &result);
    return result;
}

static napi_value RdpWidth(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpWidth == nullptr) {
        napi_create_int32(env, 0, &result);
        return result;
    }
    napi_create_int32(env, g_rdpWidth(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value RdpHeight(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpHeight == nullptr) {
        napi_create_int32(env, 0, &result);
        return result;
    }
    napi_create_int32(env, g_rdpHeight(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value RdpFrame(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpFrame == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    bool isBuffer = false;
    napi_is_arraybuffer(env, args[1], &isBuffer);
    if (!isBuffer) {
        napi_throw_error(env, "RDP_FRAME_ARG", "rdpFrame expects an ArrayBuffer");
        return nullptr;
    }
    void *data = nullptr;
    size_t len = 0;
    napi_get_arraybuffer_info(env, args[1], &data, &len);
    int got = g_rdpFrame(GetIntArg(env, args[0]), static_cast<unsigned char *>(data),
                         static_cast<unsigned long>(len));
    napi_create_int32(env, got, &result);
    return result;
}

static napi_value RdpPointer(napi_env env, napi_callback_info info)
{
    size_t argc = 4;
    napi_value args[4] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpPointer == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    int ok = g_rdpPointer(GetIntArg(env, args[0]),
                          static_cast<unsigned short>(GetIntArg(env, args[1])),
                          static_cast<unsigned short>(GetIntArg(env, args[2])),
                          static_cast<unsigned char>(GetIntArg(env, args[3])));
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value RdpKey(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpKey == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    bool down = true;
    napi_get_value_bool(env, args[2], &down);
    int ok = g_rdpKey(GetIntArg(env, args[0]), static_cast<unsigned int>(GetIntArg(env, args[1])),
                      down ? 1 : 0);
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value RdpText(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpText == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    std::string text = GetStringArg(env, args[1]);
    int ok = g_rdpText(GetIntArg(env, args[0]), text.c_str());
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value RdpWheel(napi_env env, napi_callback_info info)
{
    size_t argc = 5;
    napi_value args[5] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_rdpWheel == nullptr) {
        napi_get_boolean(env, false, &result);
        return result;
    }
    int ok = g_rdpWheel(GetIntArg(env, args[0]),
                        static_cast<unsigned short>(GetIntArg(env, args[1])),
                        static_cast<unsigned short>(GetIntArg(env, args[2])),
                        static_cast<short>(GetIntArg(env, args[3])),
                        static_cast<short>(GetIntArg(env, args[4])));
    napi_get_boolean(env, ok == 0, &result);
    return result;
}

static napi_value RdpClose(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (EnsureLib() && g_rdpClose != nullptr) {
        g_rdpClose(GetIntArg(env, args[0]));
    }
    return nullptr;
}

static std::string FwdLastErrorStr()
{
    if (g_fwdLastError == nullptr) {
        return std::string();
    }
    std::vector<unsigned char> buf(1024);
    int got = g_fwdLastError(buf.data(), static_cast<unsigned long>(buf.size()));
    return got > 0 ? std::string(reinterpret_cast<char *>(buf.data()), got) : std::string();
}

static napi_value FwdStart(napi_env env, napi_callback_info info)
{
    size_t argc = 7;
    napi_value args[7] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_fwdStart == nullptr) {
        napi_throw_error(env, "SSH_KERNEL_MISSING", KERNEL_MISSING_MSG);
        return nullptr;
    }
    long long sid = GetIntArg(env, args[0]);
    int kind = static_cast<int>(GetIntArg(env, args[1]));
    std::string localHost = GetStringArg(env, args[2]);
    int localPort = static_cast<int>(GetIntArg(env, args[3]));
    std::string remoteHost = GetStringArg(env, args[4]);
    int remotePort = static_cast<int>(GetIntArg(env, args[5]));
    long long id = g_fwdStart(sid, kind, localHost.c_str(),
                              static_cast<unsigned short>(localPort), remoteHost.c_str(),
                              static_cast<unsigned short>(remotePort));
    if (id < 0) {
        std::string err = FwdLastErrorStr();
        napi_throw_error(env, "FWD_START_FAILED", err.c_str());
        return nullptr;
    }
    napi_create_int64(env, id, &result);
    return result;
}

static napi_value FwdState(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_fwdState == nullptr) {
        napi_create_int32(env, -1, &result);
        return result;
    }
    napi_create_int32(env, g_fwdState(GetIntArg(env, args[0])), &result);
    return result;
}

static napi_value FwdError(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    napi_value result = nullptr;
    if (!EnsureLib() || g_fwdError == nullptr) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    std::vector<unsigned char> buf(1024);
    int got = g_fwdError(GetIntArg(env, args[0]), buf.data(),
                         static_cast<unsigned long>(buf.size()));
    napi_create_string_utf8(env, got > 0 ? reinterpret_cast<char *>(buf.data()) : "",
                            got > 0 ? got : 0, &result);
    return result;
}

static napi_value FwdStop(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    if (EnsureLib() && g_fwdStop != nullptr) {
        g_fwdStop(GetIntArg(env, args[0]));
    }
    return nullptr;
}

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc[] = {
        {"connect", nullptr, Connect, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"write", nullptr, Write, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"readBase64", nullptr, ReadBase64, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"resize", nullptr, Resize, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"state", nullptr, State, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"lastError", nullptr, LastError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"close", nullptr, Close, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpList", nullptr, SftpList, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpRead", nullptr, SftpRead, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpRemove", nullptr, SftpRemove, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpMkdir", nullptr, SftpMkdir, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpWrite", nullptr, SftpWrite, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpRename", nullptr, SftpRename, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpLastError", nullptr, SftpLastError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sshExec", nullptr, SshExec, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sessionOpen", nullptr, SessionOpen, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sessionExec", nullptr, SessionExec, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sessionClose", nullptr, SessionClose, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpListS", nullptr, SftpListS, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpReadS", nullptr, SftpReadS, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpRemoveS", nullptr, SftpRemoveS, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"sftpMkdirS", nullptr, SftpMkdirS, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"openAsync", nullptr, OpenAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"asyncState", nullptr, AsyncState, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"asyncSid", nullptr, AsyncSid, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"asyncError", nullptr, AsyncError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"execAsync", nullptr, ExecAsync, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"execResult", nullptr, ExecResult, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"asyncResult", nullptr, AsyncResult, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncOpen", nullptr, VncOpen, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncState", nullptr, VncState, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncError", nullptr, VncError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncWidth", nullptr, VncWidth, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncHeight", nullptr, VncHeight, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncFrame", nullptr, VncFrame, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncPointer", nullptr, VncPointer, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncKey", nullptr, VncKey, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncText", nullptr, VncText, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncWheel", nullptr, VncWheel, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncRefresh", nullptr, VncRefresh, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"vncClose", nullptr, VncClose, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpOpen", nullptr, RdpOpen, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpState", nullptr, RdpState, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpError", nullptr, RdpError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpWidth", nullptr, RdpWidth, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpHeight", nullptr, RdpHeight, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpFrame", nullptr, RdpFrame, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpPointer", nullptr, RdpPointer, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpKey", nullptr, RdpKey, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpText", nullptr, RdpText, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpWheel", nullptr, RdpWheel, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rdpClose", nullptr, RdpClose, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"fwdStart", nullptr, FwdStart, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"fwdState", nullptr, FwdState, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"fwdError", nullptr, FwdError, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"fwdStop", nullptr, FwdStop, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module sbmSshModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "sbmssh",
    .nm_priv = nullptr,
    .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterSbmSshModule(void)
{
    napi_module_register(&sbmSshModule);
}
