# Regnvakt – signerad test-IPA

## Aktuellt läge

Den ordinarie GitHub Actions-workflowen kör simulatorernas XCTest och bygger en osignerad iOS Release-app. Den skapar inte en IPA. En fysisk iPhone kräver en signerad app med en giltig provisioning profile.

Appens Bundle ID är `app.walnut8211.vadra`. Appens deployment target är iOS 17.0.

## GitHub Actions-secrets som behövs

Konfigurera följande secrets i repositoryts Settings → Secrets and variables → Actions. Lägg aldrig certifikat, lösenord, profiler eller privata nycklar i Git, workflow-loggar eller vanliga repository-filer.

| Secret | Innehåll |
|---|---|
| `IOS_CERTIFICATE_BASE64` | Base64-kodad Apple-utvecklingscertifikatfil i .p12-format, inklusive privat nyckel |
| `IOS_CERTIFICATE_PASSWORD` | Lösenordet som skyddar .p12-filen |
| `IOS_PROVISIONING_PROFILE_BASE64` | Base64-kodad provisioning profile för Bundle ID `app.walnut8211.vadra` |
| `IOS_TEAM_ID` | Apple Developer Team ID |

Certifikatet måste vara giltigt och profilen måste matcha certifikatet, appens Bundle ID och den avsedda iPhone-enheten eller en registrerad enhetsgrupp. För direkt installation på en registrerad iPhone används normalt en Apple Development-profil. Ad Hoc-distribution kräver en Ad Hoc-profil och att enhetens UDID finns med.

## Säker byggprocess

En manuell signerad workflow ska:

1. Köras endast vid uttrycklig manuell start – aldrig automatiskt vid varje push.
2. Bygga från den exakta commit som redan har godkänd simulator-XCTest och osignerad Release-build.
3. Importera .p12 till en temporär, lösenordsskyddad macOS-keychain.
4. Installera provisioning profile i runnerns temporära profilkatalog.
5. Kontrollera att profilen och certifikatet matchar Bundle ID och Team ID.
6. Bygga Release med signing identity och provisioning profile specificerade.
7. Exportera IPA med Xcodes exportOptions.plist och rätt metod för vald profil.
8. Kontrollera IPA-arkivet och signaturen innan artefakten laddas upp.
9. Ladda upp IPA som en tidsbegränsad GitHub Actions-artifact. Ingen App Store Connect- eller TestFlight-uppladdning ska ske.

Workflowen ska avbrytas med ett tydligt fel om någon secret saknas eller om certifikat/profil inte matchar. Den får inte falla tillbaka till osignerad IPA eller skapa en artefakt som påstås vara installerbar.

## Verifiering på fysisk iPhone

En lyckad signering och IPA-export är bara förutsättningen för installation. Efter installation ska appversion, buildnummer och commit-SHA dokumenteras och den manuella testplanen i `NOTIFICATION_DEVICE_TEST_PLAN.md` genomföras. Simulatorresultat bevisar inte faktisk notisleverans eller bakgrundskörning på iPhone.

## Medvetet ej gjort

- Inga certifikat eller profiler har skapats eller laddats upp.
- Inga Apple-konton eller enheter har ändrats.
- Ingen IPA har skapats eller distribuerats.
- Ingen TestFlight- eller App Store Connect-uppladdning har gjorts.
