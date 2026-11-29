# CI #1088 – verifiering av frosttester, Release-build och IPA

Datum: 2026-11-29  
Branch: `feature/frost-notification-audit`  
Commit som byggdes: `9659daa24045fa72ead2fdfbd8d7ce48001d9bb2`  
Workflow run: [#1088](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46256241371)  
Run ID: `46256241371`

## Resultat

CI #1088 avslutades med `success`. Samtliga steg passerade:
- Checkout, Xcode-val och installation av XcodeGen.
- Rendering av appikonen och Xcode-projektgenerering.
- Val av iPhone-simulator.
- Frost-/notisrelaterade XCTest.
- iOS device Release-build.
- IPA-paketering och artifact-uppladdning.

## Artifact och integritetskontroll

- Artifact: `Regnvakt-1.0.1088-build-1088.1`
- Artifact ID: `15307778743`
- Artifact ZIP-storlek: 4 986 761 byte
- Artifact ZIP SHA-256: `0cd31b940dad8ef1379d793857784d1ab862ec4fb78f65d4dbd91d36e5ab3599`
- Inbäddad IPA: `Regnvakt-1.0.1088-build-1088.1.ipa`
- IPA-storlek: 5 030 588 byte
- IPA SHA-256: `a6ceebaaf8879194ecefedce39239073d915d4bda17733d59c28f0ebf32d0aff`
- Artifact ZIP och IPA ZIP klarade integritetskontroll (`testzip() = None`).

## IPA-metadata och signering

Inbäddad `Payload/Regnvakt.app/Info.plist` verifierar:
- Bundle ID: `app.walnut8211.vadra`
- Appversion: `1.0.1088`
- Buildnummer: `1088.1`
- BGTaskScheduler: `app.walnut8211.vadra.weather-refresh`
- Background mode: `fetch`

Ingen `embedded.mobileprovision` eller `_CodeSignature` finns i IPA:n. Den är därför **osignerad och inte direkt installerbar** utan giltig signering och provisioning.

## Filer, tester och begränsningar

- Denna verifieringsrapport är dokumentation; ingen produktionskod ändrades i verifieringsinsatsen.
- XCTest, Release-build, paketering, artifact-uppladdning, ZIP-integritet och IPA-metadata är verifierade.
- Ingen fysisk iPhone-testning har genomförts. Notisleverans i bakgrunden, kallstartsroute och faktisk BGAppRefresh-körning är fortfarande ej verifierade.
- Enhetstester N01–N12 i `docs/NOTIFICATION_DEVICE_TEST_PLAN.md` återstår och kräver signerad installation.

## Git och PR

- Branch: `feature/frost-notification-audit`
- Byggd commit: `9659daa24045fa72ead2fdfbd8d7ce48001d9bb2`
- Denna rapport läggs till som separat dokumentationscommit och utlöser därmed en ny CI-körning som ska följas upp.
- PR #1 hålls öppen som Draft mot `feature/wind-radar`. Ingen merge.

## Nästa steg

1. Verifiera CI-körningen som utlöses av denna dokumentationscommit.
2. Fortsätt med signerad installation och fysiska enhetstester N01–N12 när signering finns.
3. Ändra inte status till färdig för notiskedjan förrän de fysiska testerna är dokumenterade.
