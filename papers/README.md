# Papers

Drafts built from the measurement log (`docs/measurements.md`); every number
must come from a logged report. Numbers in both drafts: report of commit
6de3432 (2026-12-19) and the pass study entries of 2026-12-18/19.

| Draft | Venue | Limit | Deadline | Submit |
|---|---|---|---|---|
| `cgo27-src/` | CGO 2027 Student Research Competition (Salt Lake City, Mar 20-24; remote participation allowed) | 500 words, 1 page, SIGPLAN format | Jan 15, 2027 AoE | https://cgo27src.hotcrp.com |
| `programming27-src/` | ‹Programming› 2027 Student Research Competition (Kyoto, Mar 15-19; in person) | 800 words, 2 pages excl. references, acmart sigconf | Jan 18, 2027 AoE | email programming.src.utsc@utoronto.ca |

Build: `latexmk -pdf main.tex` in each folder (acmart and pgfplots are in
TeX Live and on Overleaf). Not compiled yet: page counts are unchecked.

Before submitting:
- [ ] ACM student membership (required by both)
- [ ] ask both SRC chairs whether the same work may go to both competitions
- [ ] funding for Kyoto (‹Programming› has no remote option)
- [ ] fill in the TODOs: student email, advisor name, TPDE author list
- [ ] compile; check one page (CGO) and two pages (‹Programming›)
- [ ] re-check numbers against the latest report; decide on "Ten Times" in the title (9.9x on this Mac, Linux numbers pending)
- [ ] advisor reads both drafts
