# PHASE 5 RECOVERY VALIDATION REPORT (R1 - R8)

**Suite:** `Phase5/Tests/TestPhase5Recovery.mq5` (plus `TestPhase5Execution.mq5` R5/R8 telemetry initialization checks)  
**Machine-Readable Output:** `Phase5/Reports/AutomatedTests/Tests/test_recovery.csv`  
**Result:** **8 / 8 PASS (`0 FAIL`)**

| Case | Scenario | Verified Behaviour | Status |
|---|---|---|---|
| **R1** | Empty clean restart | `SaveState` + `LoadState` restores `0` open trades and exact `lastEvaluatedBarTime` | PASS |
| **R2** | Single & multi-group metadata persistence | Persists and restores 2 active 3-trade groups (6 trades) accurately across restart | PASS |
| **R3** | Multi-group ID allocation post-restore | `AllocateOpportunityId()` increments safely (`>= 3`) with zero ID collision | PASS |
| **R4** | Manual/offline position closure | Closing 1 position shrinks active list cleanly (`6 -> 5`) without resurrecting phantom entries | PASS |
| **R5** | Partial position close | `partialClosedVolume` and remaining `lotSize` track cleanly; `CBrokerExecutionEngine::ProcessTick()` & `CTradeTransactionManager::ProcessTransaction()` update intermediate deals | PASS |
| **R6** | Partial fill / comment recovery | `ParseGroupOrderComment("G42_T2")` recovers `prefix="G"`, `groupId=42`, `tradeIndex=1` | PASS |
| **R7** | Reconnection reconciliation lock | `CPositionRecoveryManager::MarkUnreconciled()` blocks new orders until `ReconcileStartup()` succeeds | PASS |
| **R8** | External SL/TP modification | `externalStopModifiedCount` & live SL/TP sync track manual edits without overwriting them | PASS |

*Note: Live broker terminal restarts on connected `MetaQuotes-Demo` account should also be executed interactively during the 2-4 week forward-testing window per `Documentation/PHASE5_FORWARD_TEST_PROTOCOL.md`.*
