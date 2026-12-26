# CI #1089 – dokumentationscommit verifierad

Datum: 2026-11-29  
Branch: `feature/frost-notification-audit`  
Commit som byggdes: `17f34ab68c00f45d8a9ba75dc6cf3cc1a1a0bbf9`  
Workflow run: [#1089](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46257124838)  
Run ID: `46257124838`

## Resultat

CI #1089 avslutades med `success`. Alla steg passerade: projektgenerering, frost-/notis-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact-uppladdning.

## Artifact verifierad

- Artifact: `Regnvakt-1.0.1089-build-1089.1`
- Artifact ID: `15308956200`
- Artifact ZIP: 4 986 773 byte
- Artifact ZIP SHA-256: `b88b5ca1e279c1502c73ec2c445c82b5bbda5d1bee83174e39f118261b43086b`
- Inbäddad IPA: `Regnvakt-1.0.1089-build-1089.1.ipa`
- IPA: 5 030 588 byte
- IPA SHA-256: `351fc9bda44c602b7c9476a84c60f59000577cea8d40680720d20efbef9aa9cc`
- Både artifact ZIP och IPA klarade integritetskontroll (`testzip() = None`).

## IPA-metadata och signering

Verifierad Info.plist:
- Bundle ID: `app.walnut8211.vadra`
- Version: `1.0.1089`
- Build: `1089.1`
- BGTaskScheduler: `app.walnut8211.vadra.weather-refresh`
- Background mode: `fetch`

Ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är osignerad och kan inte installeras direkt utan giltig signering/provisioning.

## Tester, filer och kvarstående arbete

- CI bekräftar XCTest, Release-build och paketering.
- Artifact laddades ned; båda ZIP-arkiven integritetskontrollerades; Info.plist och signeringsstatus inspekterades.
- Denna verifieringsrapport är dokumentation; ingen produktionskod ändrades.
- Ingen fysisk iPhone-testning är genomförd. N01–N12 återstår och kräver signerad installation. CI bevisar inte faktisk bakgrundsleverans, kallstartsroute eller schemaläggning av BGAppRefresh på enheten.

## Git och PR

- Branch: `feature/frost-notification-audit`
- Byggd commit: `17f34ab68c00f45d8a9ba75dc6cf3cc1a1a0bbf9`
- PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.
- Denna rapport läggs till som separat dokumentationscommit, vilket utlöser en ny CI-körning som ska följas upp.

## Nästa steg

1. Kontrollera CI för dokumentationscommitten.
2. Lös signerings-/installationsblockeraren.
3. Genomför och dokumentera fysiska enhetstester N01–N12.
