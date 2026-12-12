# CI #1090 – verifierad bygg och IPA

Datum: 2026-11-29  
Branch: `feature/frost-notification-audit`  
Byggd commit: `36b90cddda260734844b49bee24902bb1e67c57f`  
Workflow run: [#1090](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/46266676395)  
Run ID: `46266676395`

## Resultat

CI #1090 avslutades med `success`. Följande steg passerade:
- Projektgenerering och appikonrendering
- Val av iPhone-simulator
- Frost-/notis-XCTest
- iOS device Release-build
- IPA-paketering
- Artifact-uppladdning

## Artifact och integritetskontroll

- Artifact: `Regnvakt-1.0.1090-build-1090.1`
- Artifact ID: `15311904610`
- Artifact ZIP: 4 986 766 byte
- Artifact ZIP SHA-256: `8864fb49e124c17244036a1f7050d2d487a3d1a3d4f135386df0b13704ceef4e`
- Inbäddad IPA: `Regnvakt-1.0.1090-build-1090.1.ipa`
- IPA: 5 030 588 byte
- IPA SHA-256: `36d7ae474cc6199f1a154cd153dae2ec2899b0f6b64911baad9e20266e7ba37f`
- Artifact ZIP och IPA klarade ZIP-integritetskontroll (`testzip() = None`).

## IPA-metadata och signering

Verifierad `Info.plist`:
- Bundle ID: `app.walnut8211.vadra`
- Version: `1.0.1090`
- Build: `1090.1`
- BGTaskScheduler: `app.walnut8211.vadra.weather-refresh`
- Background mode: `fetch`

Ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är osignerad och kan inte installeras direkt utan giltig signering/provisioning.

## Tester och begränsningar

- GitHub Actions bekräftar att frost-/notis-XCTest, iOS Release-build och paketering passerade.
- Artifact ZIP laddades ned och kontrollerades lokalt; inbäddad IPA inspekterades.
- Fysisk iPhone-testning är inte genomförd. N01–N12 återstår och kräver signerad installation.
- CI bevisar inte faktisk notisleverans, kallstartsroute eller att iOS kör BGAppRefresh på en viss tid.

## Git och PR

- Branch: `feature/frost-notification-audit`
- Byggd commit: `36b90cddda260734844b49bee24902bb1e67c57f`
- PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.
- Denna rapport är dokumentation; ingen produktionskod ändrades.

## Nästa steg

1. Kontrollera CI för denna dokumentationscommit.
2. Lös signerings-/installationsblockeraren.
3. Genomför och dokumentera fysiska enhetstester N01–N12.
