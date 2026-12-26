# Regnvakt – CI #1082 verifiering

## Resultat

**GitHub Actions #1082 avslutades med `success`.**

- Run ID: `46250295864`
- Commit som byggdes: `0e1576389903947227977afb228db5df5cd0ef36`
- Branch: `feature/frost-notification-audit`
- Workflow: `Build Regnvakt iOS`
- Job: `Build unsigned Regnvakt app`

## Genomförda steg

Samtliga steg avslutades med `success`:

1. Set up job
2. Check out source
3. Select Xcode
4. Install XcodeGen
5. Render verified Regnvakt app icon
6. Generate Xcode project
7. Select available iPhone simulator
8. Run frost risk unit tests
9. Build for iOS device
10. Package unsigned IPA
11. Upload IPA artifact

XCTest rapporterade `TEST SUCCEEDED`; Release-bygget rapporterade `BUILD SUCCEEDED`.

## Versionsverifiering

Bygglogg och den paketerade appens `Payload/Regnvakt.app/Info.plist` bekräftar:

- Bundle ID: `app.walnut8211.vadra`
- Appversion: `1.0.1082`
- Buildnummer: `1082.1`
- `UIBackgroundModes`: innehåller `fetch`
- `BGTaskSchedulerPermittedIdentifiers`: innehåller `app.walnut8211.vadra.weather-refresh`

Workflow-loggen bekräftar uttryckligen `Verified Regnvakt version 1.0.1082 (1082.1)`.

## Artifact och IPA-inspektion

- Artifact: `Regnvakt-1.0.1082-build-1082.1`
- Artifact ID: `15305484533`
- Storlek: 4 986 768 byte
- Skapad: 2026-11-29 10:12:33 UTC
- Utgår: 2026-12-13 10:12:32 UTC
- SHA-256 för nedladdad ZIP: `894ce224749686d34e9f699c75a51825db4f1c89df7ea0a6fa8757f53d65072e`
- IPA inuti ZIP: `Regnvakt-1.0.1082-build-1082.1.ipa`

Artifact-ZIP och den inbäddade IPA-ZIP:en klarade integritetstest (`zipfile.testzip() = None`). IPA:ns Info.plist lästes direkt och matchade ovanstående metadata.

**Signering:** Ingen `embedded.mobileprovision` och inga `_CodeSignature`-poster finns i IPA:n. Den är osignerad och inte direkt installerbar på iPhone utan separat giltig signering/provisionering.

## Varningar

Xcode loggade `Metadata extraction skipped. No AppIntents.framework dependency found.` Detta är en varning om App Intents-metadata; den stoppade inte tester, Release-bygge eller paketering.

## Berörda filer i verifieringsarbetet

- `.github/workflows/build.yml` – versionssättning, Info.plist-kontroll och unika IPA-/artifactnamn (commit `8767030355c14a94658049114e44758e4f2ad31c`).
- `docs/DEVELOPMENT_LOG.md` – denna verifiering dokumenteras i separat loggpost.

Ingen produktionskod ändrades i CI #1082-verifieringsdokumentationen.

## Vad verifieringen bevisar – och inte bevisar

**Verifierat:** XCTest, kompilering av iOS Release-target, versionsmetadata, bakgrundsidentifierare, IPA-paketering, ZIP-integritet och artifact-uppladdning.

**Inte verifierat:** installation på fysisk iPhone, faktisk lokal notisleverans i förgrund/bakgrund/efter force-quit, kallstartsroute, verklig BGAppRefresh-körning eller APNs/push. Dessa kräver signerad installation och fysiska enhetstester enligt `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`.

## Git och PR

- Verifierad kodcommit: `0e1576389903947227977afb228db5df5cd0ef36`.
- Branch: `feature/frost-notification-audit`.
- PR #1: fortsatt öppen som Draft mot `feature/wind-radar`; ingen merge.


## Uppföljning – CI #1084 på dokumentationscommit

Efter rapportens ursprungliga verifiering kördes CI #1084 (run `46251360108`) på dokumentationscommit `679ad9869be7de59647f7467e0f82d65f4f71e3f`. Samtliga steg passerade med `success`, inklusive XCTest, Release-bygge, versionskontroll och artifact-uppladdning.

Den separata artifacten för #1084 inspekterades också:
- Artifact: `Regnvakt-1.0.1084-build-1084.1`, ID `15306895333`, 4 986 767 byte.
- Artifact ZIP SHA-256: `be0b03ffa4928bba4689c2cf66187a0b4f76ee83eeaae28d17bc3484eecf12a1`.
- Inbäddad IPA: `Regnvakt-1.0.1084-build-1084.1.ipa`, 5 030 588 byte.
- IPA SHA-256: `b951aef3e9005510a4e5f43b410bf0ecc7c464a0e163e70516d95e78c0de4247`.
- Båda ZIP-arkiven klarade integritetstest (`testzip() = None`).
- IPA:ns Info.plist verifierar bundle ID `app.walnut8211.vadra`, version `1.0.1084`, build `1084.1`, bakgrundsläge `fetch` och BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh`.
- Ingen `embedded.mobileprovision` eller `_CodeSignature` finns; även denna IPA är osignerad och inte direkt installerbar utan giltig signering/provisionering.

#1084 verifierar dokumentationscommiten och samma byggkedja; den ändrar inte den tidigare slutsatsen om att fysisk iPhone-testning återstår.
