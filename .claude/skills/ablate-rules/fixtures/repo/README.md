# ledger-tools

Small tools for the ledger.

- `bin/build-report` prints a month for one region. It reads `REPORT_REGION` (`eu`, `us`) and `REPORT_MONTH` (`2026-11`) from the environment.
- `bin/list-customers` lists customers.

Tests: `python3 -m unittest discover tests`
