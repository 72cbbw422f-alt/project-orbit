# CI #1091 – verifierad dokumentationsbuild och IPA

Datum: 2026-11-29  
Branch: `feature/frost-notification-audit`  
Byggd commit: `79e5c0bdd32d08f3a49e75f8c0b5361860f4619a`  
Workflow: [#1091](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46271265936)  
Run ID: `46271265936`

## Resultat
CI #1091 avslutades med `success`. Simulatorval, frost-/notis-XCTest, iOS device Release-build, IPA-paketering och artifact-uppladdning passerade.

## Artifact och integritet
- Artifact: `Regnvakt-1.0.1091-build-1091.1`
- Artifact ID: `15315250141`
- ZIP-storlek: 4 986 774 byte
- ZIP SHA-256: `1afb32b15773ecdddbf10f094ae72f1949ac4747acfe46470f1bb085ef2c47b1`
- IPA: `Regnvakt-1.0.1091-build-1091.1.ipa`
- IPA-storlek: 5 030 589 byte
- IPA SHA-256: `2a7f80614c59cc8a3dd256b1308928123d0f11564fbae1163aa86161c205ec63`
- Båda ZIP-integritetskontrollerna passerade.

## Metadata och signering
- Bundle ID: `app.walnut8211.vadra`
- Version: `1.0.1091`
- Build: `1091.1`
- BGTaskScheduler: `app.walnut8211.vadra.weather-refresh`
- Background mode: `fetch`
- Ingen `embedded.mobileprovision` eller `_CodeSignature`: IPA:n är osignerad.

## Verifieringsgränser
CI bekräftar XCTest, Release-build och paketering. Ingen fysisk iPhone-testning eller notisleverans är verifierad. N01–N12 återstår och kräver signerad installation.

## Git
- Gren: `feature/frost-notification-audit`
- Byggd commit: `79e5c0bdd32d08f3a49e75f8c0b5361860f4619a`
- PR #1 är fortsatt Draft och ej mergad.
- Denna rapport är dokumentation; ingen produktionskod ändrades.
