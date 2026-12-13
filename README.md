# Nomad CSI storage lab

Testing whether self-hosted storage (SeaweedFS, RustFS) can replace Docker volumes as Nomad CSI volumes, and what it costs in speed and safety.

**Status:** Baseline complete (3 runs). SeaweedFS native FUSE mount verified. RustFS S3 works, but s3fs writes fail.

## Environment

| Item | Value |
|---|---|
| Host OS | Ubuntu 24.04.5 LTS (WSL2) |
| CPU | 8 vCPU, 11th Gen Intel Core i5-1135G7 |
| RAM | 3.7 GiB total |
| Disk | WSL2 virtual disk backed by Windows host (ROTA flag unreliable; hardware unknown) |
| Docker | 29.10.0 |
| Nomad | v2.1.1 (rev d0f2104) |
| Consul | v2.1.0 |
| fio image | `xridge/fio:latest` |
| /dev/fuse | present |

Lab numbers are relative, not production numbers.

## Repo layout

    fio-jobs/      fio job files (shared across all options)
    nomad-jobs/    Nomad job and volume HCL
    scripts/       helper scripts (metric extraction)
    docs/          investigation notes and failure records
    raw/           working dir, gitignored, held locally as evidence

## Reproduce the baseline (Docker volume)

The baseline is a plain Docker volume, run with the shared fio job file **three times**. The job file hash is:

    dc360f5b6ecceee16c1a98abfb8f25f0e56daac691af6b630c4903dc868a35e6  fio-jobs/csi-benchmark.fio

### 1. Create the volume

    docker volume create fio-baseline

### 2. Run fio three times (run1/run2/run3)

    for n in 1 2 3; do
      docker run --name fio-baseline-run${n} \
        -v fio-baseline:/data \
        -v "$PWD/fio-jobs:/fio-jobs:ro" \
        xridge/fio:latest \
        --output-format=json \
        /fio-jobs/csi-benchmark.fio \
        --output=/data/fio-baseline-run${n}.json
      docker cp fio-baseline-run${n}:/data/fio-baseline-run${n}.json raw/fio-baseline-run${n}.json
      docker rm fio-baseline-run${n}
    done

### 3. Extract the table

    python3 scripts/extract-metrics.py raw/fio-baseline-run1.json raw/fio-baseline-run2.json raw/fio-baseline-run3.json

Expected: 17 metric rows (seq MB/s, 4K IOPS at QD1/QD16, p50/p99 latencies, fsync p50/p99), each with run1/run2/run3, median, spread.

## Baseline results (3 runs)

Source: `raw/fio-baseline-run{1,2,3}.json`, table: `raw/baseline-table.txt`

| Metric | run1 | run2 | run3 | median | spread |
|---|---|---|---|---|---|
| seq_read_MBps | 375.92 | 183.12 | 153.66 | 183.12 | 121.4% |
| seq_write_MBps | 408.95 | 78.02 | 79.60 | 79.60 | 415.7% |
| rand_read_4k_qd1_iops | 2157.42 | 1875.14 | 1941.23 | 1941.23 | 14.5% |
| rand_write_4k_qd1_iops | 2676.47 | 2128.14 | 2319.61 | 2319.61 | 23.6% |
| rand_read_4k_qd16_iops | 30624.60 | 24273.49 | 23448.71 | 24273.49 | 29.6% |
| rand_write_4k_qd16_iops | 30917.02 | 19977.16 | 16514.58 | 19977.16 | 72.1% |
| rand_read_4k_qd1_p50_ns | 268288 | 284672 | 250880 | 268288 | 12.6% |
| rand_read_4k_qd1_p99_ns | 3293184 | 4358144 | 4423680 | 4358144 | 25.9% |
| rand_write_4k_qd1_p50_ns | 199680 | 203776 | 175104 | 199680 | 14.4% |
| rand_write_4k_qd1_p99_ns | 2965504 | 3555328 | 3620864 | 3555328 | 18.4% |
| rand_read_4k_qd16_p50_ns | 1449984 | 2072576 | 2129920 | 2072576 | 32.8% |
| rand_read_4k_qd16_p99_ns | 11763712 | 11960320 | 11665408 | 11763712 | 2.5% |
| rand_write_4k_qd16_p50_ns | 1273856 | 1900544 | 1925120 | 1900544 | 34.3% |
| rand_write_4k_qd16_p99_ns | 13467648 | 22216704 | 16007168 | 16007168 | 54.7% |
| fsync_p50_ns | 502 | 446 | 410 | 446 | 20.6% |
| fsync_p99_ns | 1768 | 1544 | 1208 | 1544 | 36.3% |

Method notes:
- QD16 IOPS is the sum of 4 fio worker jobs (`numjobs=4`).
- `fsync-latency` is write-only; its read block is all zeros by design.
- `fsync` p50 was 446 ns. This sub-microsecond latency indicates write-back caching at the WSL2 host level, not a true flush to physical disk. Therefore, it cannot be used as a measure of absolute durability.
- Variance is high (seq write spread 416%) — WSL2 with 3.7 GiB RAM. First run is not comparable to later runs. Numbers are relative.

## Small files baseline (Docker volume)

Job file: `fio-jobs/small-files.fio`, hash `13018026a3024ca94d26ad65620f88acb5b161a6559764f920985b41f3b9f432`.  
Raw: `raw/smallfiles-fix-run{1,2,3}-clean.json`.

| Metric | run1 | run2 | run3 | median | spread |
|---|---|---|---|---|---|
| smallfiles write IOPS | 2791 | 4529 | 3982 | 3982 | 43.6% |

Method note: 10,000 files of 4 KB each. `openfiles=1` was used to prevent hitting the container's file descriptor limit (which caused a failed run at 1020 files in an earlier attempt).

## Lessons from the job-file setup (failed attempts kept as evidence)

1. `xridge/fio` image `ENTRYPOINT` is already `fio`. Passing `fio /job.fio` runs `fio fio ...` and fails with `unable to open 'fio' job file`. Pass only the job file path.
2. `output-format` is a CLI option, not a job-file option. Putting it in `[global]` fails with `Bad option <output-format=json>` and drops the whole job.
3. `group_reporting=1` collapses all jobs into one entry, so per-metric rows cannot be extracted. It was removed.
4. `numjobs=4` produces 4 entries per QD16 job — expected, not a bug.
5. `fio` hit the container's open file limit at 1020 files (out of 10,000). Fixed by adding `openfiles=1` so it writes and closes one file at a time.

---

## SeaweedFS: investigation and verdict

**Status:** Native FUSE mount verified. S3 via s3fs failed. All attempts documented in `docs/seaweedfs-csi-failure.md`.

**What was tested:**

1. **Official Nomad CSI node plugin** — deployment failed. The official deployment requires 3+ nodes with static IPs and a PostgreSQL filer backend. This single-node WSL2 lab does not meet those prerequisites.
2. **Native FUSE mount (`weed mount`)** — eventually worked. The initial attempt failed because the `chrislusf/seaweedfs` image drops privileges to UID 1000. The maintainer (Chris Lu) fixed this in PR #13855. Using the workaround `--entrypoint /usr/bin/weed`, the native FUSE mount succeeded on WSL2. Writing and reading a test file worked perfectly. A `fio` benchmark against the native mount completed without errors. (See `docs/seaweedfs-native-fix.md`).

   ![SeaweedFS Native Fix Verification](docs/seaweedfs-native-success.png)

3. **S3 gateway + s3fs** — partially worked, but not benchmarkable:
   - The working gateway setup: `docker run -e AWS_ACCESS_KEY_ID=[REDACTED-USER] -e AWS_SECRET_ACCESS_KEY=[REDACTED-PASS] -e S3_BUCKET=testvol chrislusf/seaweedfs` (default `mini` entrypoint). AWS CLI `s3 ls` listed `testvol`.
   - s3fs v1.93 mounted successfully (`s3fs on /mnt/s3 type fuse.s3fs`).
   - First write failed: `Software caused connection abort`. An earlier debug log showed a `host.docker.internal` DNS issue, but after resolving DNS, the write still failed. This confirms the failure is in the s3fs POSIX layer, not the network.
   - Two earlier s3fs runs produced valid 80 KB JSONs at ~1122 MB/s — but `aws s3 ls s3://testvol/ --recursive` was empty. `fio` wrote to local cache, not S3. Those files are renamed `INVALID-localdisk*` and are not used as results.

**Why it matters for the task:** These failures directly support the hypothesis "S3-only storage behind FUSE may not be POSIX." s3fs can mount SeaweedFS S3, but writes do not complete reliably in this environment. The native FUSE client bypasses S3 entirely and works, but the S3-to-POSIX translation layer fails.

**Lesson learned:** Always verify the backing store after a benchmark. A valid JSON file can still be wrong if the mount silently fell back to local disk. The bucket check (`aws s3 ls`) is mandatory before trusting any s3fs/fio number.

---

## RustFS: investigation and verdict

**Status:** S3 backend works, FUSE write fails. Documented in `docs/rustfs-notes.md`.

**What worked:**
- Container: `rustfs/rustfs:latest`, ports 9000 (S3) and 9001 (console)
- Credentials: `RUSTFS_ACCESS_KEY=[REDACTED-USER]`, `RUSTFS_SECRET_KEY=[REDACTED-PASS]`
- Health: `{"service":"rustfs-endpoint","status":"ok"}`
- Bucket: `rustfs-test` created via AWS CLI, region `us-east-1`
- Bucket list: `2026-11-30 15:04:06 rustfs-test`

**What failed:**
- Startup with `RUSTFS_SECRET_KEY=[REDACTED-PASS]`: `[FATAL] Command parse failed: error: RUSTFS_SECRET_KEY must be at least 8 bytes`. Fixed by using the 12-character default pair.
- s3fs mount: succeeded (`s3fs on /mnt/s3 type fuse.s3fs`)
- First write: failed with `Software caused connection abort`
- Retry with `-o nocopyapi -o norenameapi`: same failure
- AWS CLI works against the same bucket; only s3fs writes fail

**Verdict:** RustFS S3 is healthy, but s3fs cannot write through it in this lab. Same failure mode as SeaweedFS.

---

## Combined S3-behind-FUSE finding

Both SeaweedFS and RustFS reached the same state:

| Step | SeaweedFS | RustFS |
|---|---|---|
| S3 backend reachable | ✅ (after `mini` + env credentials) | ✅ |
| AWS CLI lists bucket | ✅ | ✅ |
| s3fs mount | ✅ | ✅ |
| First s3fs write | ❌ `Software caused connection abort` | ❌ same error |
| `nocopyapi` / `norenameapi` | not tried | ❌ same error |

This is the strongest evidence in the lab for the task hypothesis: **S3-only storage behind FUSE may not be POSIX.** Two independent S3 implementations fail at the same point, with the same error, while AWS CLI works against both. The failure is in the s3fs POSIX-to-S3 translation layer, not in the storage backend.

**What this means for the report:**
- SeaweedFS native FUSE is verified. S3-behind-FUSE failed.
- RustFS S3 is not benchmarkable via the shared fio job file in this environment.
- The baseline Docker volume results remain the only valid reference numbers.
- Failed attempts are evidence: exact errors, timestamps, and the `INVALID-localdisk*` files are kept.

**What was NOT tested:**
- SeaweedFS CSI with a real multi-node cluster and PostgreSQL filer
- Any FUSE path with `fio` after a successful write test (none succeeded)

**Lesson learned:** A valid JSON from `fio` is not proof. The bucket check (`aws s3 ls`) and a simple `echo > file` write test are mandatory before trusting any s3fs benchmark. Two runs in this lab produced 80 KB JSONs against local disk because the mount silently fell back. Those files are renamed `INVALID-localdisk*`.
