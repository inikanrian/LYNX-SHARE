// posix_spawn untuk Android API < 28 (bionic baru menyediakannya sejak API 28).
// Sertakan setelah <spawn.h>. Di platform lain header ini tidak melakukan apa-apa.
#pragma once

#if defined(LYNX_SPAWN_COMPAT_TEST) || (defined(__ANDROID__) && __ANDROID_API__ < 28)

#ifndef LYNX_SPAWN_COMPAT_TEST
 #include <spawn.h>
#endif
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

struct __posix_spawn_file_actions
{
    struct Action { int type, fd, newFd, flags; mode_t mode; std::string path; };
    std::vector<Action> list;
};

struct __posix_spawnattr
{
    short flags = 0;
    pid_t group = 0;
    sigset_t mask {}, defaults {};
};

inline int posix_spawn_file_actions_init (posix_spawn_file_actions_t* a) { *a = new __posix_spawn_file_actions(); return 0; }
inline int posix_spawn_file_actions_destroy (posix_spawn_file_actions_t* a) { delete *a; *a = nullptr; return 0; }
inline int posix_spawn_file_actions_addclose (posix_spawn_file_actions_t* a, int fd) { (*a)->list.push_back ({ 0, fd, -1, 0, 0, {} }); return 0; }
inline int posix_spawn_file_actions_adddup2 (posix_spawn_file_actions_t* a, int fd, int newFd) { (*a)->list.push_back ({ 1, fd, newFd, 0, 0, {} }); return 0; }
inline int posix_spawn_file_actions_addopen (posix_spawn_file_actions_t* a, int fd, const char* path, int flags, mode_t mode)
{
    (*a)->list.push_back ({ 2, fd, -1, flags, mode, path });
    return 0;
}

inline int posix_spawnattr_init (posix_spawnattr_t* a) { *a = new __posix_spawnattr(); return 0; }
inline int posix_spawnattr_destroy (posix_spawnattr_t* a) { delete *a; *a = nullptr; return 0; }
inline int posix_spawnattr_setflags (posix_spawnattr_t* a, short flags) { (*a)->flags = flags; return 0; }
inline int posix_spawnattr_setpgroup (posix_spawnattr_t* a, pid_t group) { (*a)->group = group; return 0; }
inline int posix_spawnattr_setsigmask (posix_spawnattr_t* a, const sigset_t* s) { (*a)->mask = *s; return 0; }
inline int posix_spawnattr_setsigdefault (posix_spawnattr_t* a, const sigset_t* s) { (*a)->defaults = *s; return 0; }

inline int posix_spawn (pid_t* pid, const char* path, const posix_spawn_file_actions_t* actions,
                        const posix_spawnattr_t* attr, char* const argv[], char* const envp[])
{
    int report[2];
    if (pipe (report) != 0)
        return errno;

    const int out = fcntl (report[1], F_DUPFD_CLOEXEC, 100);
    close (report[1]);
    if (out < 0) { const int e = errno; close (report[0]); return e; }
    fcntl (report[0], F_SETFD, FD_CLOEXEC);

    const pid_t child = fork();
    if (child < 0) { const int e = errno; close (report[0]); close (out); return e; }

    if (child == 0)
    {
        // Hanya panggilan yang aman setelah fork.
        auto fail = [out] { const int e = errno; (void) ! write (out, &e, sizeof (e)); _exit (127); };

        if (attr != nullptr)
        {
            const auto& at = **attr;
            if ((at.flags & POSIX_SPAWN_SETPGROUP) && setpgid (0, at.group) != 0) fail();
            if (at.flags & POSIX_SPAWN_SETSIGDEF)
                for (int s = 1; s < NSIG; ++s)
                    if (sigismember (&at.defaults, s) == 1) signal (s, SIG_DFL);
            if ((at.flags & POSIX_SPAWN_SETSIGMASK) && sigprocmask (SIG_SETMASK, &at.mask, nullptr) != 0) fail();
        }

        if (actions != nullptr)
            for (const auto& a : (*actions)->list)
            {
                if (a.type == 0) close (a.fd);
                else if (a.type == 1)
                {
                    if (a.fd == a.newFd) { if (fcntl (a.fd, F_SETFD, 0) != 0) fail(); }
                    else if (dup2 (a.fd, a.newFd) < 0) fail();
                }
                else
                {
                    const int fd = open (a.path.c_str(), a.flags, a.mode);
                    if (fd < 0) fail();
                    if (fd != a.fd) { if (dup2 (fd, a.fd) < 0) fail(); close (fd); }
                }
            }

        execve (path, argv, envp);
        fail();
    }

    close (out);
    int error = 0;
    ssize_t n;
    do n = read (report[0], &error, sizeof (error)); while (n < 0 && errno == EINTR);
    close (report[0]);

    if (n == (ssize_t) sizeof (error)) { waitpid (child, nullptr, 0); return error; }
    if (pid != nullptr) *pid = child;
    return 0;
}

#endif
