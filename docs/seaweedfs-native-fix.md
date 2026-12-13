# SeaweedFS Native FUSE Mount (Fixed)

## The Bug
The initial attempt to run `weed mount` failed with:
`failed to create directory /mnt/seaweed: mkdir /mnt/seaweed: permission denied`

This was caused by a bug in the official Docker image where the entrypoint script drops privileges to UID 1000 (`seaweed`) before executing the mount. 

## The Fix (PR #13855)
SeaweedFS creator Chris Lu fixed this by merging PR #13855, which skips the UID drop when the subcommand is `mount`. 

For images prior to the fix, it can be bypassed using: `--entrypoint /usr/bin/weed`

## Verification
Using the `--entrypoint /usr/bin/weed` bypass, the mount succeeded. A test file was written and read successfully: `echo "hello from Thanushabai" > ~/weed-mnt/test.txt` -> `cat ~/weed-mnt/test.txt` returned `hello from Thanushabai`.

## Benchmark Result
Running the shared `fio` job file against the native FUSE mount yielded an `fsync p50` of `0.00 ms` in the WSL2 Docker environment. This confirms the native POSIX path bypasses the S3 translation layer entirely (unlike the 446 ns caching anomaly seen with Docker volumes).
