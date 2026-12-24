# Build steps

The app was planned as 104 steps in four files. Each step is a prompt for Claude Code. The prompts themselves are in Turkish.

| File | Phases | Steps |
|---|---|---|
| [`01-temel-backend-onboarding.md`](01-temel-backend-onboarding.md) | 0, 1, 2 | P001–P023 |
| [`02-katalog-antrenman.md`](02-katalog-antrenman.md) | 3, 4 | P024–P045 |
| [`03-ml-skor.md`](03-ml-skor.md) | 5, 6 | P046–P071 |
| [`04-koc-sosyal-abonelik-yayin.md`](04-koc-sosyal-abonelik-yayin.md) | 7, 8, 9, 10, 11 | P072–P104 |

Which steps are done is recorded in [`../ILERLEME.md`](../ILERLEME.md).

## Running a step

1. Open Claude Code in the repository root. `CLAUDE.md`, which holds the shared rules, is loaded by itself.
2. Paste the code block of the step unchanged. One step per session, then `/clear`.
3. Check the points of the "Kabul" (acceptance) line yourself.
4. Make sure the box in `ILERLEME.md` is ticked and there is one commit named `P0xx: <summary>`.

Every prompt assumes that Claude reads `CLAUDE.md` and the document sections it names, does the work, writes tests and updates
`ILERLEME.md`. Tests run in GitHub Actions, not on the local machine. Where an older prompt says otherwise, `CLAUDE.md` applies.

## Labels

- `[MANUEL]`: the owner's work (opening accounts, dashboard settings, creating keys). Claude gives directions and checks the result.
- `[ARAŞTIRMA]`: research. The result is a decision and a report, to be approved before going on.
- `[PARALEL]`: independent of the main line; can run in a second session at the same time.

## When a step gets stuck

- Build or test failure: paste the error as it is and ask for the root cause. Do not have the test switched off.
- Step too large: ask for two or three smaller steps and start with the first.
- Conflict with [`../00-KARARLAR.md`](../00-KARARLAR.md): settle the decision and change the document first, then the code.
