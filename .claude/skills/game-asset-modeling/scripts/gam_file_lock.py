"""Exclusive process locks for asset claims, manifests and render slots."""
import os

if os.name != "nt":
    from fcntl import flock, LOCK_EX, LOCK_NB, LOCK_UN
else:
    import errno
    import msvcrt
    import time

    LOCK_EX, LOCK_NB, LOCK_UN = 2, 4, 8

    def flock(file, operation):
        file.seek(0)
        if operation == LOCK_UN:
            msvcrt.locking(file.fileno(), msvcrt.LK_UNLCK, 1)
            return
        # Windows supports locking a region that extends beyond end-of-file.
        while True:
            try:
                msvcrt.locking(file.fileno(), msvcrt.LK_NBLCK, 1)
                return
            except OSError as exc:
                if operation & LOCK_NB or exc.errno not in (errno.EACCES,errno.EDEADLK,errno.EAGAIN):
                    raise
                time.sleep(0.1)
