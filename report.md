# Nomad CSI storage: test self-hosted storage against Docker volumes

## 1. Header

| Item | Value |
|---|---|
| Date | 2026-12-04 |
| Author | Thanushabai |
| Host OS | Ubuntu 24.04.5 LTS (WSL2) |
| CPU | 8 vCPU, 11th Gen Intel Core i5-1135G7 @ 2.40GHz |
| RAM | 3.7 GiB total |
| Disk | WSL2 virtual disk backed by Windows host (ROTA flag unreliable; underlying hardware unknown) |
| Docker | 29.10.0 |
| Nomad | v2.1.1 (rev d0f2104) |
| Consul | v2.1.0 |
| SeaweedFS | `chrislusf/seaweedfs:latest` (30GB 4.55 a98c9e271) |
| SeaweedFS CSI driver | `chrislusf/seaweedfs-csi-driver` (deployment failed, see 7) |
| RustFS | `rustfs/rustfs:latest` |
| fio | `xridge/fio:latest` |
| fio job hash (block I/O) | `dc360f5b6ecceee16c1a98abfb8f25f0e56daac691af6b630c4903dc868a35e6` |
| fio job hash (small files) | `13018026a3024ca94d26ad65620f88acb5b161a6559764f920985b41f3b9f432` |
| Git commits | `14155e9` (small files), `2d79555` (failure drill) |

Lab numbers are relative, not production numbers.

## 2. Summary

**Answer:** A self-hosted S3 system (SeaweedFS or RustFS) can run in this lab, but neither can replace a Docker volume through a FUSE mount for POSIX workloads. Both S3 backends worked with the AWS CLI, both s3fs mounts succeeded, and both failed on the first write with `Software caused connection abort`. The Docker volume baseline is the only fully measured option.

**Recommendation (short):**

| Workload | Option | Reason |
|---|---|---|
| Database | Docker volume | `fsync` and POSIX required; S3-behind-FUSE failed |
| Object store | RustFS or SeaweedFS S3 (native API) | Both worked with AWS CLI; do not put FUSE in front |
| Uploads | Docker volume | Needs atomic rename and POSIX |
| Cache | Docker volume | Latency-sensitive |
| Logs | Docker volume | Append + `fsync` |

**Three biggest risks:**
1. S3-behind-FUSE silently falls back to local cache, producing valid-looking but wrong benchmark numbers (seen twice in this lab).
2. SeaweedFS CSI requires a 3+ node cluster and PostgreSQL filer; the single-node lab could not deploy it.
3. Failure drill showed an interrupted upload loses the in-flight object (data lost), so clients must retry.

**What could not be verified:**
- SeaweedFS CSI on a real multi-node cluster
- RustFS native FUSE (only s3fs was tried)
- Full fio block-I/O matrix on SeaweedFS or RustFS (both unbenchmarkable via FUSE)
- Inventory and migration-plan assumptions (documents not received)

## 3. Inventory

**BLOCKED.** The mentor's stateful services list was not received. No rows can be filled. A1 cannot pass until the list arrives. Source file: pending from mentor.

## 4. Research

See `docs/research.md`. One table per option (SeaweedFS, RustFS, MinIO, Garage) with maintenance, license, CSI support, POSIX notes, and links tagged verified/blog-only. Read date: 2026-12-02.

## 5. Lab

- Docker 29.10.0; Nomad v2.1.1 dev mode; Consul v2.1.0 dev mode.
- **Baseline:** named Docker volume `fio-baseline`, `xridge/fio:latest`.
- **Small files:** named Docker volume `fio-smallfiles`, 10,000 files of 4 KB, write + unlink.
- **SeaweedFS:** `chrislusf/seaweedfs` with `mini`, env credentials `[REDACTED-USER]` / `[REDACTED-PASS]`, bucket `testvol`.
- **RustFS:** `rustfs/rustfs:latest`, env credentials `[REDACTED-USER]` / `[REDACTED-PASS]`, bucket `rustfs-test`.
- **Reset procedure:** `docker rm -f <containers>; docker volume rm fio-baseline fio-smallfiles`.

## 6. Results

### 6.1 Block I/O baseline (Docker volume)

Job file: `fio-jobs/csi-benchmark.fio`, hash `dc360f5b6ecceee16c1a98abfb8f25f0e56daac691af6b630c4903dc868a35e6`.  
Raw: `raw/fio-baseline-run{1,2,3}.json`. Table: `raw/baseline-table.txt`.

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

**Method note:** `fsync` p50 was 446 ns. This sub-microsecond latency indicates write-back caching at the WSL2 host level, not a true flush to physical disk.

### 6.2 Small files baseline (Docker volume)

Job file: `fio-jobs/small-files.fio`, hash `13018026a3024ca94d26ad65620f88acb5b161a6559764f920985b41f3b9f432`.  
Raw: `raw/smallfiles-fix-run{1,2,3}-clean.json`.

| Metric | run1 | run2 | run3 | median | spread |
|---|---|---|---|---|---|
| smallfiles write IOPS | 2791 | 4529 | 3982 | 3982 | 43.6% |

**Method note:** 10,000 files of 4 KB each. `openfiles=1` was used to prevent hitting the container's file descriptor limit.

### 6.3 SeaweedFS and RustFS

Not benchmarkable via the shared fio job file. Both S3 backends reached "s3fs mounted, first write failed". See sections 7 and 8.

## 7. Failure drill

See `docs/failure-drill.md`. Storage killed mid-upload (RustFS, 50 MB). Upload aborted, object never committed, 404 Key does not exist after restart. **Verdict: data lost** (in-flight object only; no corruption). Timestamps `13:49:46 -> 13:49:48 -> 13:49:57 UTC`. Before checksum `302a4050...c19d`; after: no object.

## 8. Plan check

**BLOCKED.** The migration plan document was not received. No assumptions can be quoted or given a verdict. A6 cannot pass until the document arrives.

## 9. Recommendation

| Workload | Option | Reason | Evidence | What would change the answer |
|---|---|---|---|---|
| Database | Docker volume | Needs `fsync`, locks, atomic rename; S3-behind-FUSE failed | 6.1 `fsync` p50 446 ns (cache); 7 | A working POSIX FUSE mount with passing write test |
| Object store | RustFS S3 (native API) | AWS CLI works; no FUSE needed | `docs/rustfs-notes.md` | Loss of S3 compatibility or durability issues |
| Uploads | Docker volume | Needs atomic rename; s3fs failed | Section 7 | A FUSE layer that passes atomic rename test |
| Cache | Docker volume | Latency-sensitive; S3 round-trip too slow | 6.1 QD1 latencies | A local cache layer with measured hit rate |
| Logs | Docker volume | Append + `fsync`; s3fs `fsync` unverified | 6.1 `fsync`; 7 | `fsync` test over a working FUSE mount |

## 10. Limits

- Lab numbers are relative; not production numbers.
- Baseline variance is high (seq write spread 416%) on 3.7 GiB WSL2.
- Small-files test used `openfiles=1` to avoid hitting file descriptor limits, and `unlink=1` (create+delete in one job); no separate read pass.
- SeaweedFS CSI not tested on a real multi-node cluster.
- RustFS native FUSE not tested; only s3fs.
- Inventory and Plan check blocked on mentor documents.
- `raw/` is gitignored except for the 7 allowlisted evidence files.

## 11. Appendix

**Raw files (local, `raw/`):**
- `fio-baseline-run{1,2,3}.json`
- `baseline-table.txt`
- `fio-job-sha256.txt`
- `smallfiles-fix-run{1,2,3}.json` and `-clean.json`
- `small-files-job-hash.txt`
- `drill-timeline.txt`, `drill-checksum-before.txt`, `drill-checksum-after.txt` (missing)
- `INVALID-localdisk*.json` (failed s3fs runs, kept as evidence)

**Docs:**
- `docs/seaweedfs-csi-failure.md`
- `docs/rustfs-notes.md`
- `docs/failure-drill.md`
- `docs/research.md`
- `docs/s3fs-debug-logs.txt`

**Job files:**
- `fio-jobs/csi-benchmark.fio` (`dc360f5b`)
- `fio-jobs/small-files.fio` (`13018026`)

**Scripts:**
- `scripts/extract-metrics.py`
