# Regnvakt – verifiering CI #1060

Datum: 2026-11-29  
Gren: `feature/frost-notification-audit`  
Kodcommit: `de4a1d8ca923650c8ff8e6eaf6cdcbb905369a5d`  
Workflow: [Build #1060](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46201479708)  
Run ID: `46201479708`

## Resultat

CI #1060 slutfördes med `success`. Följande steg passerade:
- XcodeGen-installation
- Rendering av verifierad appikon
- Xcode-projektgenerering
- Val av iPhone-simulator
- Frost-/notisrelaterade XCTest
- iOS device Release-build
- IPA-paketering
- Artifact-uppladdning

## Artifact och IPA-kontroll

- Artifact: `Regnvakt-unsigned-IPA`
- Artifact ID: `15286086703`
- Storlek på ZIP: 4 985 441 byte
- SHA-256 för ZIP: `3e23f3c8ffab91b12b011330e82c33417b9180e0418e430cf4c58dcfcfe857c1`
- Giltig till: 2026-12-12 23:40:22 UTC
- ZIP innehåller `VADER-unsigned.ipa`.
- IPA SHA-256: `0a9f66a6f12f774046ca2559568b6ce58b4a78c84a96443976a628bc8d8cc438`
- Bundle ID: `app.walnut8211.vadra`
- Appversion: `1.0.1060`
- Build: `1060.1`
- `Payload/Regnvakt.app` finns i IPA.
- Ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är avsiktligt osignerad.

## Berörda kodfiler i kodändringen

- `VADER/WeatherWatchRules.swift`: validering av notisens destination före persistens.
- `VADER/VADERApp.swift`: delegate sparar/publicerar endast validerad notisroute.
- `Tests/WeatherNotificationBudgetTests.swift`: tester för giltig och ogiltig route-payload.

## Verifieringsgränser och kvarstående arbete

CI bekräftar XCTest, Release-kompilering och paketering för exakt kodcommit ovan. Det bekräftar inte att iOS faktiskt levererar notiser i bakgrunden eller när appen är avslutad. Följande återstår på fysisk iPhone:
1. Leverans när appen ligger i bakgrunden.
2. Leverans när appen är helt avslutad.
3. Tryck på notis ska öppna rätt bevakad ort, även vid kallstart.
4. Kontrollera deduplicering och att borttagna platser inte ger gamla notiser.
5. Kontrollera att SMHI-notiser inte påverkas av vanlig vädervaktsstädning.

IPA:n är inte signerad/provisionerad och är därför inte direkt installationsklar. Använd inte äldre IPA 1.0.1055 för att verifiera ändringen i kodcommit `de4a1d8`.

## Git och integration

- Kodbranch: `feature/frost-notification-audit`
- Kodcommit som byggdes: `de4a1d8ca923650c8ff8e6eaf6cdcbb905369a5d`
- Dokumentationsfil skapad separat efter CI-verifiering.
- PR #1 är fortsatt Draft mot `feature/wind-radar`.
- Ingen merge eller produktionsändring har gjorts.
