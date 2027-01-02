# Regnvakt – CI-verifiering #1077 och #1078

Datum: 2026-11-29  
Branch: `feature/frost-notification-audit`  
Verifierad kodcommit: `23fc7cc6656e804cd0801d10a4a31aec636834f8`  
PR: [#1 – Regnvakt: reliable frost alerts and smoother wind radar](https://github.com/72cbbw422f-alt/project-orbit/pull/1)

## Resultat

Båda körningarna slutfördes med `success`.

| Run | Run ID | Commit | Resultat |
|---|---:|---|---|
| #1077 | `46245785645` | `b2f609560db4fcd4472cc6308d8c4f0230c59665` | success |
| #1078 | `46245804793` | `23fc7cc6656e804cd0801d10a4a31aec636834f8` | success |

För #1078 kontrollerades samtliga steg i jobbet:

1. Checkout source
2. Select Xcode
3. Install XcodeGen
4. Render verified app icon
5. Generate Xcode project
6. Select iPhone simulator
7. Run frost risk unit tests
8. Build for iOS device
9. Package unsigned IPA
10. Upload IPA artifact

Alla steg avslutades med `success`.

## IPA-artefakt från #1078

- Namn: `Regnvakt-unsigned-IPA`
- Artifact ID: `15304567426`
- Storlek: 4 986 740 bytes
- SHA-256: `29d56fb3628c31552ecdf377229236ff46d1bac2eb216778ecaa5487bc8b1f02`
- Skapad: 2026-11-29 09:26:59 UTC
- Utgår: 2026-12-13 09:26:57 UTC
- [GitHub Actions #1078](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46245804793)

Artefakten är avsiktligt osignerad. Den saknar därmed den signering/provisioning som krävs för normal installation på fysisk iPhone.

## Statisk granskning efter grön CI

Granskade:
- `VADER/VADERApp.swift`
- `VADER/NotificationSettingsView.swift`
- `VADER/WeatherService.swift`
- `project.yml`
- `.github/workflows/build.yml`
- `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`

Kontroller:
- BGTaskScheduler-identifieraren i appdelegate överensstämmer med identifieraren i byggd Info.plist-kontroll.
- Bakgrundsbegäran schemaläggs med tidigaste start efter 30 minuter; iOS avgör faktisk körning.
- Nästa begäran skickas in när en bakgrundsuppgift startar.
- Completion skyddas mot dubbel anropning när normal avslutning konkurrerar med expiration handler.
- Avbrutet bakgrundsarbete ska inte skriva över resultatet efter att expiration redan avslutat uppgiften.
- Diagnostik visar status, start/slut, tidigaste begärda tid, platsräkning, fel, överhoppade platser, senaste lyckade hämtning och körtid.
- Bakgrundsuppdateringen är avgränsad till vanliga Open-Meteo-vädervakter; SMHI ingår inte i detta jobb.
- Testplanen innehåller N01–N12 för verklig iPhone-verifiering.

Inget verifierat kodfel hittades i denna statiska granskning. Ingen produktionskod ändrades.

## Kvarstår

- Signerad installation på fysisk iPhone.
- Genomför och dokumentera N01–N12 i `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`.
- Verifiera särskilt leverans i bakgrunden/efter force quit, notisklick till rätt plats och kallstart.
- BGAppRefreshTask är best effort; frånvaro av körning vid en viss tid är inte ensam bevis på kodfel.
- Grön CI bevisar inte verklig iOS-notisleverans eller bakgrundskörning på enheten.

## Git och PR

Denna verifieringsrapport läggs till som en separat dokumentationscommit på `feature/frost-notification-audit`. PR #1 förblir öppen och draft mot `feature/wind-radar`. Ingen merge eller produktionsändring är godkänd eller utförd.
