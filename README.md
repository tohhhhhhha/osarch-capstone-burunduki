# osarch-capstone-burunduki

Virtual lab for a 15-person Almaty startup: one Windows 11 node, one Ubuntu Server node and a private network between them. User onboarding, inventory and backup are automated with PowerShell and bash.

Status: in progress, started 22.12.2026

## Team and roles

| Member | GitHub | Responsible for |
|---|---|---|
| Togzhan | @tohhhhhhha | Repository, README, Ubuntu node, bash onboarding and inventory, Linux runbook |
| Ayaulym | @aamangeldykyzyy | Windows node, PowerShell onboarding and inventory, Windows runbook |
| Zhansaya | @kimtteyo | Main lab machine, network design, hardware standard, backup script, network runbook |

## Planned environment

| Host | OS | IP | Mask | Gateway | DNS |
|---|---|---|---|---|---|
| srv01 | Ubuntu Server 24.04 | 192.168.60.10 | 255.255.255.0 | none on the lab network | hosts file |
| ws01 | Windows 11 Enterprise Evaluation | 192.168.60.21 | 255.255.255.0 | none | hosts file |

## Repository

- `docs/`: architecture, hardware standard, decision log
- `scripts/`: PowerShell and bash scripts
- `runbooks/`: instructions for three failures
- `evidence/`: deployment walkthrough, build log, screenshots

## How to deploy

To be written and tested on a clean machine.
