# Splash startup stability plan

## Scope

Make the splash minimum display delay configurable for deterministic tests and cover its startup decisions. Preserve the production two-second minimum, repository boundaries, and all route destinations. Do not change setup or authentication behavior.

## Acceptance criteria

- Production startup keeps its two-second minimum display duration.
- Tests can inject a zero delay to exercise routing without advancing fake time by two seconds.
- An incomplete setup routes to `/setup`; completed setup with an admin routes to `/login`; completed setup without an admin routes to `/setup`.
- A storage error displays Retry, and retry re-runs initialization and preserves the error UI if storage still fails.
- Removing the splash before the delay expires cancels pending startup work and leaves no fake timer.
- Tests use repository fakes only; no business database or backup is opened.

## Implementation steps

1. Add focused routing and disposal tests using in-memory-free repository fakes and an injected delay.
2. Confirm the injection tests fail against the current constructor.
3. Add the optional delay parameter and preserve the two-second default.
4. Run splash tests, the app smoke test, changed-file analysis, formatter, and `git diff --check`.
5. Update `COMPLETION_AUDIT.md`, `DEVELOPMENT_STATE.md`, `NEXT_TASK.md`, and `REPAIR_PROGRESS.md` with verified results and the next bounded gap.

## Files

- `lib/features/splash/presentation/splash_screen.dart`
- `test/features/splash_storage_failure_test.dart`
- `test/features/splash_startup_test.dart`
- `docs/agent/COMPLETION_AUDIT.md`
- `docs/agent/DEVELOPMENT_STATE.md`
- `docs/agent/NEXT_TASK.md`
- `docs/agent/REPAIR_PROGRESS.md`
