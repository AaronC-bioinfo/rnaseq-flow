# Data inventory

The real datasets the pipeline is run on. Nothing here is in Git: FASTQ files go to `data/` (git-ignored).

## Dataset A — airway (Himes et al. 2014)

Airway smooth muscle cells from 4 donors (cell lines), untreated or treated with dexamethasone (1 µM, 18 h).
These are the 8 runs in the Bioconductor `airway` package, which we use later to check our results (M4-T07).

| | |
|---|---|
| GEO | GSE52778 |
| BioProject / ENA study | PRJNA229998 / SRP033351 |
| Platform | Illumina HiSeq 2000, paired-end, 63 bp reads, Phred+33 |
| Design | 4 cell lines × 2 conditions (untreated, Dex) |
| Source of numbers | ENA file report (`data/airway_runs.tsv`, md5 `688cf56efdeb81dba2ff5b7460f93b23`) |
| Checked against | fresh ENA Portal API query, 2026-12-10 (see below) |

### The 8 runs

`read_count` is the ENA spot count. In runs with 3 FASTQ files it includes unpaired reads (see the next section),
so the pairs column is what the pipeline actually uses.

| Run | ENA sample_title | Cell line | Condition | BioSample | read_count | Read pairs | Unpaired reads | FASTQ files | FASTQ bytes | GB |
|---|---|---|---|---|---:|---:|---:|---:|---:|---:|
| SRR1039508 | N61311_untreated | N61311 | untreated | SAMN02422669 | 22,935,521 | 22,935,521 | 0 | 2 | 2,474,784,435 | 2.47 |
| SRR1039509 | N61311_Dex | N61311 | Dex | SAMN02422675 | 21,155,707 | 21,155,707 | 0 | 2 | 2,296,947,367 | 2.30 |
| SRR1039512 | N052611_untreated | N052611 | untreated | SAMN02422678 | 28,136,282 | 28,136,282 | 0 | 2 | 3,181,630,118 | 3.18 |
| SRR1039513 | N052611_Dex | N052611 | Dex | SAMN02422670 | 43,356,464 | 16,823,088 | 26,533,376 | 3 | 3,293,041,510 | 3.29 |
| SRR1039516 | N080611_untreated | N080611 | untreated | SAMN02422682 | 30,043,024 | 27,298,970 | 2,744,054 | 3 | 3,110,479,920 | 3.11 |
| SRR1039517 | N080611_Dex | N080611 | Dex | SAMN02422673 | 34,298,260 | 34,298,260 | 0 | 2 | 4,063,715,156 | 4.06 |
| SRR1039520 | N061011_untreated | N061011 | untreated | SAMN02422683 | 34,575,286 | 21,275,888 | 13,299,398 | 3 | 3,054,751,464 | 3.05 |
| SRR1039521 | N061011_Dex | N061011 | Dex | SAMN02422677 | 41,152,075 | 23,487,860 | 17,664,215 | 3 | 3,547,965,778 | 3.55 |
| **Total** | | | | | **255,652,619** | **195,411,576** | **60,241,043** | **20** | **25,023,315,748** | **25.02** |

- All 20 files: **25.02 GB** (23.30 GiB).
- Only the `_1`/`_2` paired files: **21.72 GB** (21,723,731,678 bytes).
- Both are over the 5 GB agent limit, so the download (M4-T03) is done by Aaron.

### Runs with an unpaired file

SRR1039513, SRR1039516, SRR1039520 and SRR1039521 have a third file, `<run>.fastq.gz`, holding reads whose mate was lost.

| Run | Unpaired file bytes | Share of spots unpaired |
|---|---:|---:|
| SRR1039513 | 1,453,190,296 | 61.2% |
| SRR1039516 | 151,357,429 | 9.1% |
| SRR1039520 | 727,117,482 | 38.5% |
| SRR1039521 | 967,918,863 | 42.9% |

How the pairs were counted: every read is 63 bp, so `pairs = base_count / 63 − read_count` and
`unpaired = read_count − pairs`. This was checked on SRR1039513. The first 20 KB of its unpaired file (byte-range request)
starts at spot `16823089`, and its `_1` file starts at spot `1`, so the file has exactly 16,823,088 pairs.
In all 8 runs `base_count` divides by 63 exactly.

Still to decide (M4-T02/M4-T05): whether to fetch and use the unpaired files. The samplesheet has only `fastq_1`/`fastq_2`,
so as it stands the pipeline would use the pairs only. SRR1039513 then has the fewest reads (16.8 M pairs vs 21–34 M for the others).

### FASTQ files and md5 (from ENA)

URLs are `ftp.sra.ebi.ac.uk/vol1/fastq/SRR103/00<last digit>/<run>/<file>`.

| Run | File | Bytes | md5 |
|---|---|---:|---|
| SRR1039508 | SRR1039508_1.fastq.gz | 1,243,786,980 | d57df747bc142e9850074d512ab9d6db |
| SRR1039508 | SRR1039508_2.fastq.gz | 1,230,997,455 | 3331c6a9e0183ff9d398a3292dd45f66 |
| SRR1039509 | SRR1039509_1.fastq.gz | 1,144,872,640 | 49400c5685f36f830a277a59004b119d |
| SRR1039509 | SRR1039509_2.fastq.gz | 1,152,074,727 | ab4410a432cc18c1b9f10f93634e5310 |
| SRR1039512 | SRR1039512_1.fastq.gz | 1,592,766,115 | a35f30576f25ea548c7b3a28895a81cf |
| SRR1039512 | SRR1039512_2.fastq.gz | 1,588,864,003 | 83bbe3c587d9477938826ea19c53a281 |
| SRR1039513 | SRR1039513.fastq.gz | 1,453,190,296 | b3073b5b057f24208ac1853fdd4b5875 |
| SRR1039513 | SRR1039513_1.fastq.gz | 918,567,614 | 945cb34259d6dbf0362fe9018f769de4 |
| SRR1039513 | SRR1039513_2.fastq.gz | 921,283,600 | ecb43490d03c9b325352e70488d58611 |
| SRR1039516 | SRR1039516.fastq.gz | 151,357,429 | 8f97b3dc8170ecd6fffb39101c3e5bf5 |
| SRR1039516 | SRR1039516_1.fastq.gz | 1,478,023,204 | 2c4d2ba3b812f14bce25966c98b5b5df |
| SRR1039516 | SRR1039516_2.fastq.gz | 1,481,099,287 | 8599c02799338b9514e8d0077a8409e4 |
| SRR1039517 | SRR1039517_1.fastq.gz | 2,034,416,969 | 1f2796f07033ec3bfab0981bd0674bb9 |
| SRR1039517 | SRR1039517_2.fastq.gz | 2,029,298,187 | 008ba2b3b589d553e3e9f8890d5481c2 |
| SRR1039520 | SRR1039520.fastq.gz | 727,117,482 | d8251c87ba3c803d4344c2b24c77b19d |
| SRR1039520 | SRR1039520_1.fastq.gz | 1,162,698,060 | ca8e0014e7ba56982adc37439cea0755 |
| SRR1039520 | SRR1039520_2.fastq.gz | 1,164,935,922 | 62838f21e66ec78030b51ee6019420ef |
| SRR1039521 | SRR1039521.fastq.gz | 967,918,863 | 637e08d030778c6581731647f3c3d8cc |
| SRR1039521 | SRR1039521_1.fastq.gz | 1,289,159,510 | 4be82ad33d7d4990bed3c4bc701dc070 |
| SRR1039521 | SRR1039521_2.fastq.gz | 1,290,887,405 | 435aa5e48ba77e4c42218930a0be0de1 |

### The other 8 runs in the study (not used)

GSE52778 also has albuterol (`_Alb`) and albuterol + Dex (`_Alb_Dex`) samples for the same 4 cell lines:
SRR1039510, SRR1039511, SRR1039514, SRR1039515, SRR1039518, SRR1039519, SRR1039522, SRR1039523.
They are in `data/airway_runs.tsv` but are not in the `airway` package and are not part of Dataset A.
All 16 runs together are 50.36 GB.

### Check against a fresh ENA query

Query (2026-12-10):

```
https://www.ebi.ac.uk/ena/portal/api/filereport?accession=PRJNA229998&result=read_run&fields=run_accession,sample_title,read_count,base_count,fastq_bytes,fastq_md5,fastq_ftp,library_layout,instrument_model,sample_accession,experiment_accession&format=tsv
```

Result: the same 16 runs, and `sample_title`, `read_count`, `fastq_bytes` and `library_layout` are identical
to `data/airway_runs.tsv` for every run. `base_count`, md5s, BioSample and experiment IDs above come from this fresh query.
