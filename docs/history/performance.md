# Performance History

## 2026-10-02 — Dashboard/Schools/Timeline Network Request Reduction
Per-request before/after audit (tracking #240/#269-#271) that found duplicate task/user fetches and an unlimited interactions payload; fixed in `TasksServiceImpl`, `TimelineViewModel`, and `DashboardView`. Cut launch requests 61→37 (384KB→260KB), the Schools list payload 269KB→106KB, and Timeline requests 10→4; the summary now lives in `docs/performance/baseline.md`.
