#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 && [ "$(uname -s)" = "Linux" ] || { echo "❌ run this on a Kubernetes playground (KillerCoda kubeadm), not your workstation."; exit 1; }
# 06-system-hardening/05-seccomp-localhost-profile - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

NS=seccomp
STAGE=/opt/course/05-05/custom.json
TARGET=/var/lib/kubelet/seccomp/profiles/custom.json

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 05: custom seccomp profile..."

# reruns: remove installed profile and pods; staging is recreated fresh
rm -f "$TARGET"
kubectl delete namespace "$NS" --ignore-not-found --wait=true >/dev/null 2>&1 || true
kubectl create namespace "$NS" >/dev/null
rm -rf /opt/course/05-05
mkdir -p /opt/course/05-05

# generous allow list: everything a Go runtime (runc init) plus a
# static busybox need to start and sleep; defaultAction blocks the rest
cat > "$STAGE" <<'EOS'
{
  "defaultAction": "SCMP_ACT_ERRNO",
  "architectures": ["SCMP_ARCH_X86_64", "SCMP_ARCH_X86", "SCMP_ARCH_X32", "SCMP_ARCH_AARCH64"],
  "syscalls": [
    {
      "names": [
        "accept", "accept4", "access", "arch_prctl", "bind", "brk",
        "capget", "capset", "chdir", "chmod", "chown", "clock_getres",
        "clock_gettime", "clock_nanosleep", "clone", "clone3", "close",
        "close_range", "connect", "copy_file_range", "dup", "dup2",
        "dup3", "epoll_create", "epoll_create1", "epoll_ctl",
        "epoll_pwait", "epoll_pwait2", "epoll_wait", "eventfd2",
        "execve", "execveat", "exit", "exit_group", "faccessat",
        "faccessat2", "fadvise64", "fallocate", "fchdir", "fchmod",
        "fchmodat", "fchown", "fchownat", "fcntl", "fdatasync", "flock",
        "fork", "fstat", "fstatfs", "fsync", "ftruncate", "futex",
        "getcwd", "getdents64", "getegid", "geteuid", "getgid",
        "getgroups", "getpeername", "getpgrp", "getpid", "getppid",
        "getpriority", "getrandom", "getresgid", "getresuid",
        "getrlimit", "getsid", "getsockname", "getsockopt", "gettid",
        "gettimeofday", "getuid", "ioctl", "kill", "listen", "lseek",
        "lstat", "madvise", "membarrier", "mkdir", "mkdirat", "mknod",
        "mknodat", "mmap", "mprotect", "mremap", "munmap", "nanosleep",
        "newfstatat", "open", "openat", "openat2", "pipe", "pipe2",
        "poll", "ppoll", "prctl", "pread64", "prlimit64", "pselect6",
        "pwrite64", "read", "readlink", "readlinkat", "recvfrom",
        "recvmsg", "rename", "renameat", "renameat2", "restart_syscall",
        "rseq", "rt_sigaction", "rt_sigprocmask", "rt_sigreturn",
        "rt_sigsuspend", "rt_sigtimedwait", "sched_getaffinity",
        "sched_yield", "select", "sendfile", "sendmsg", "sendto",
        "set_robust_list", "set_tid_address", "setgid", "setgroups",
        "setitimer", "setpgid", "setpriority", "setresgid", "setresuid",
        "setsid", "setsockopt", "setuid", "shutdown", "sigaltstack",
        "socket", "socketpair", "splice", "stat", "statfs", "statx",
        "sync", "syncfs", "sysinfo", "tgkill", "times", "tkill",
        "truncate", "umask", "uname", "unlink", "unlinkat", "utimensat",
        "vfork", "wait4", "waitid", "write", "writev"
      ],
      "action": "SCMP_ACT_ALLOW"
    }
  ]
}
EOS

python3 -m json.tool "$STAGE" >/dev/null || { echo "❌ ERROR: staged profile is not valid JSON"; exit 1; }

# prove the starting state: staged present, target absent
[ -f "$STAGE" ] || { echo "❌ ERROR: $STAGE missing"; exit 1; }
[ ! -f "$TARGET" ] || { echo "❌ ERROR: $TARGET already installed; expected absent"; exit 1; }

echo ""
echo "✅ Environment ready (profile staged in /opt/course/05-05). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 05 ==="

if [ -f "$TARGET" ] && python3 -m json.tool "$TARGET" >/dev/null 2>&1; then
  ok "profile installed at $TARGET (valid JSON)"
else
  bad "profile installed at $TARGET (missing or invalid JSON)"
fi

# accept the dictated pod-level securityContext; fall back to container level
TYPE=$(jp pod seccomp-pod -n "$NS" -o jsonpath='{.spec.securityContext.seccompProfile.type}')
PROF=$(jp pod seccomp-pod -n "$NS" -o jsonpath='{.spec.securityContext.seccompProfile.localhostProfile}')
if [ -z "$TYPE" ]; then
  TYPE=$(jp pod seccomp-pod -n "$NS" -o jsonpath='{.spec.containers[0].securityContext.seccompProfile.type}')
  PROF=$(jp pod seccomp-pod -n "$NS" -o jsonpath='{.spec.containers[0].securityContext.seccompProfile.localhostProfile}')
fi
check "seccomp-pod profile type"            "$TYPE" "Localhost"
check "seccomp-pod localhostProfile path"   "$PROF" "profiles/custom.json"
check "seccomp-pod Running"                 "$(jp pod seccomp-pod -n "$NS" -o jsonpath='{.status.phase}')" "Running"

DTYPE=$(jp pod default-pod -n "$NS" -o jsonpath='{.spec.securityContext.seccompProfile.type}')
[ -z "$DTYPE" ] && DTYPE=$(jp pod default-pod -n "$NS" -o jsonpath='{.spec.containers[0].securityContext.seccompProfile.type}')
check "default-pod profile type"            "$DTYPE" "RuntimeDefault"
check "default-pod Running"                 "$(jp pod default-pod -n "$NS" -o jsonpath='{.status.phase}')" "Running"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 05..."
kubectl delete namespace "$NS" --ignore-not-found 2>/dev/null || true
rm -f "$TARGET" || true
rm -rf /opt/course/05-05 || true
echo "✅ Scenario 05 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
