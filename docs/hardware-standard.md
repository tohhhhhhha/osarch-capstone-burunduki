# Hardware standard

What the company buys, for which role, and why. 15 people: 6 developers, 6 sales and operations, 3 management.

## The standard

| Role | People | Minimum spec | Model | Price, ₸ | Shop, date checked |
|---|---|---|---|---|---|
| Developer | 6 | 8 cores / 14 threads, **32 GB RAM**, 1 TB SSD, 14–16" | Lenovo ThinkPad T14 Gen 5 (21ML009CRT): Core Ultra 7 155U (12 cores / 14 threads), 32 GB, 1 TB, Windows 11 Pro, 1.38 kg | 1 249 560 | [satu.kz](https://satu.kz/p126526044-noutbuk-lenovo-thinkpad.html), 02.01.2027 |
| Sales & operations | 6 | 6 cores, **16 GB RAM**, 512 GB SSD, 14", up to 1.5 kg | HP ProBook 440 G11 (A22YWEA): Core Ultra 5 125U (12 cores / 14 threads), 16 GB, 512 GB, Windows 11 Pro, 1.39 kg | 585 106 | [digitime.kz](https://digitime.kz/catalog/noutbuk-hp-probook-440-g11-14-wuxgacore-ultra-5-125u16gb512gb-ssdwin11pro), 02.01.2027 |
| Management | 3 | 6 cores, 16 GB RAM, 512 GB SSD, 14", up to 1.3 kg | Lenovo ThinkPad X1 Carbon (21CB004GRT): Core i5-1235U (10 cores), 16 GB, 512 GB, Windows 11 Pro, 1.12 kg | 934 150 | [satu.kz](https://satu.kz/p114341069-noutbuk-lenovo-thinkpad.html), 02.01.2027 |

| Role | Calculation | Sum, ₸ |
|---|---|---|
| Developers | 6 × 1 249 560 | 7 497 360 |
| Sales & operations | 6 × 585 106 | 3 510 636 |
| Management | 3 × 934 150 | 2 802 450 |
| **Total for 15 people** | | **13 810 446** |

All three were listed as in stock on the day we checked. Prices change, so they must be checked again before buying.

Common to all: Windows 11 Pro (not Home), TPM 2.0, Cyrillic + Latin keyboard (Kazakh layout is a software setting), official Kazakhstan warranty rather than grey import, at least one USB-C with charging, a webcam for calls.

## Why these numbers

### RAM: the number that decides most

When the programs' working set is larger than physical RAM, the OS pages memory out to disk. Even on an NVMe SSD a page fault costs microseconds instead of the ~100 ns of a RAM access, so the machine "freezes" in bursts — that is thrashing, and no CPU upgrade fixes it.

- **Developers: 32 GB.** A developer runs exactly what this course's lab runs, plus tools. Our own lab: Windows VM 4 GB + Linux VM 2 GB, and a hypervisor allocates guest RAM up front. Add the host OS (~4 GB), an IDE (~2–3 GB), a browser with documentation (~2–4 GB) and Docker or a local database (~2–4 GB): about 16–20 GB working set. On 16 GB that pages constantly; 32 GB leaves headroom for three years. Many current thin laptops have soldered RAM, so the amount bought on day one is the amount for the laptop's life.
- **Sales/ops and management: 16 GB.** Browser, office suite, CRM and video calls. Every browser tab is a separate process; with Teams/Zoom and 20–30 tabs, 8 GB already pages. 16 GB is the minimum that does not.

### CPU

- **Developers: at least 8 cores / 14 threads.** Compiles and container builds run in parallel and scale with cores; each VM also takes vCPUs from the host scheduler (our lab gives 4 vCPUs to guests). Hardware virtualisation (AMD-V / VT-x with nested paging) is on every current Ryzen and Core chip, but check it is enabled in BIOS.
- **Others: 6 cores.** Office work is mostly single-thread latency (one spreadsheet recalculation, one page render) and waiting on the network. More cores mainly buy battery life at low clocks, which matters more to them.

### Storage

- **NVMe SSD for everyone, no HDD.** The difference users feel is random I/O latency (boot, opening programs, page file): an HDD does ~100 random IOPS, an NVMe SSD tens of thousands.
- **Developers: 1 TB.** VM disk images (our Windows VM alone grows to 64 GB), container images, repositories and build caches.
- **Others: 512 GB.** Company files live on the file server (`\\srv01\company`), not on the laptop, so local disk is for the OS, apps and cache. Data on the server is backed up; data on a laptop is not.

### Operating system

Windows 11 Pro, because Home has no full BitLocker, no Group Policy and no Hyper-V, and the company will want all three. Windows 10 is out of support since 14 October 2025, so it is not an option for new machines.

## Trade-offs

- The X1 Carbon has an older CPU than the cheaper ProBook. For management we pay for weight (1.12 kg against 1.39 kg), not for speed.
- The ProBook has one of its two memory slots free, so it can be upgraded later. The T14 comes with both slots filled, which is one more reason to buy 32 GB from the start.

## What we did not choose

- **MacBook Air/Pro for management:** good hardware, but a second OS to manage, and our scripts and runbooks are Windows/Linux. Revisit if management insists.
- **Gaming laptops for developers:** the power is there, but they are heavy, battery life is short and the GPU is not needed for this company's work.
- **8 GB models for sales:** cheapest up front, but they page under normal browser load and cannot be upgraded if RAM is soldered.
