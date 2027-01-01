# Hardware standard

What the company buys, for which role, and why. 15 people: 6 developers, 6 sales and operations, 3 management.

> **Team: to do before submitting.** The brief wants a *real* model available in Kazakhstan with its price in tenge and the date you checked. Check each model below (or replace it) on kaspi.kz, technodom.kz, sulpak.kz, mechta.kz or alser.kz, write the exact configuration, the price, the shop and the date. If the exact configuration is not sold, pick the nearest one that still meets the minimum spec and say so. Prices change weekly: check all three on the same day.

## The standard

| Role | People | Minimum spec | Model (verify) | Price, ₸ | Where / date checked |
|---|---|---|---|---|---|
| Developer | 6 | 8 cores / 16 threads, **32 GB RAM**, 1 TB NVMe SSD, 14–16" | e.g. Lenovo ThinkPad T14 Gen 5 (AMD Ryzen 7 PRO) or Lenovo ThinkPad E16 Gen 2 (Ryzen 7 / Core Ultra 7) | _____ | _____ / __.__.2027 |
| Sales & operations | 6 | 6 cores, **16 GB RAM**, 512 GB NVMe SSD, 14", ≤1.5 kg | e.g. Lenovo ThinkPad E14 Gen 6, HP ProBook 440 G11, ASUS ExpertBook B1 | _____ | _____ / __.__.2027 |
| Management | 3 | 6–8 cores, 16 GB RAM, 512 GB NVMe SSD, 14", ≤1.3 kg, long battery | e.g. HP EliteBook 840 G11, Dell Latitude 7450, Lenovo ThinkPad X1 Carbon Gen 12 | _____ | _____ / __.__.2027 |

**Total:** 6 × _____ + 6 × _____ + 3 × _____ = **_____ ₸**

Common to all: Windows 11 Pro (not Home), TPM 2.0, Cyrillic + Latin keyboard (Kazakh layout is a software setting), official Kazakhstan warranty rather than grey import, at least one USB-C with charging, a webcam for calls.

## Why these numbers

### RAM: the number that decides most

When the programs' working set is larger than physical RAM, the OS pages memory out to disk. Even on an NVMe SSD a page fault costs microseconds instead of the ~100 ns of a RAM access, so the machine "freezes" in bursts — that is thrashing, and no CPU upgrade fixes it.

- **Developers: 32 GB.** A developer runs exactly what this course's lab runs, plus tools. Our own lab: Windows VM 4 GB + Linux VM 2 GB, and a hypervisor allocates guest RAM up front. Add the host OS (~4 GB), an IDE (~2–3 GB), a browser with documentation (~2–4 GB) and Docker or a local database (~2–4 GB): about 16–20 GB working set. On 16 GB that pages constantly; 32 GB leaves headroom for three years. Many current thin laptops have soldered RAM, so the amount bought on day one is the amount for the laptop's life.
- **Sales/ops and management: 16 GB.** Browser, office suite, CRM and video calls. Every browser tab is a separate process; with Teams/Zoom and 20–30 tabs, 8 GB already pages. 16 GB is the minimum that does not.

### CPU

- **Developers: 8 cores / 16 threads.** Compiles and container builds run in parallel and scale with cores; each VM also takes vCPUs from the host scheduler (our lab gives 4 vCPUs to guests). Hardware virtualisation (AMD-V / VT-x with nested paging) is on every current Ryzen and Core chip, but check it is enabled in BIOS.
- **Others: 6 cores.** Office work is mostly single-thread latency (one spreadsheet recalculation, one page render) and waiting on the network. More cores mainly buy battery life at low clocks, which matters more to them.

### Storage

- **NVMe SSD for everyone, no HDD.** The difference users feel is random I/O latency (boot, opening programs, page file): an HDD does ~100 random IOPS, an NVMe SSD tens of thousands.
- **Developers: 1 TB.** VM disk images (our Windows VM alone grows to 64 GB), container images, repositories and build caches.
- **Others: 512 GB.** Company files live on the file server (`\\srv01\company`), not on the laptop, so local disk is for the OS, apps and cache. Data on the server is backed up; data on a laptop is not.

### Operating system

Windows 11 Pro, because Home has no full BitLocker, no Group Policy and no Hyper-V, and the company will want all three. Windows 10 is out of support since 14 October 2025, so it is not an option for new machines.

## What we did not choose

- **MacBook Air/Pro for management:** good hardware, but a second OS to manage, and our scripts and runbooks are Windows/Linux. Revisit if management insists.
- **Gaming laptops for developers:** the power is there, but they are heavy, battery life is short and the GPU is not needed for this company's work.
- **8 GB models for sales:** cheapest up front, but they page under normal browser load and cannot be upgraded if RAM is soldered.
