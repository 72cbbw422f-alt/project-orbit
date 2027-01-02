# Regnvakt – utvecklingslogg

## 2026-11-29 – CI #1091 verifierad och artifact inspekterad

### Resultat
- CI #1091 (run `46271265936`) byggde dokumentationscommit `79e5c0bdd32d08f3a49e75f8c0b5361860f4619a` och avslutades med `success`.
- Frost-/notis-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact-uppladdning passerade.
- Artifact `Regnvakt-1.0.1091-build-1091.1`, ID `15315250141`, storlek 4 986 774 byte. ZIP SHA-256: `1afb32b15773ecdddbf10f094ae72f1949ac4747acfe46470f1bb085ef2c47b1`.
- Inbäddad IPA `Regnvakt-1.0.1091-build-1091.1.ipa`, 5 030 589 byte. IPA SHA-256: `2a7f80614c59cc8a3dd256b1308928123d0f11564fbae1163aa86161c205ec63`.
- Artifact-ZIP och IPA klarade ZIP-integritetskontroll. Info.plist verifierar bundle ID `app.walnut8211.vadra`, version `1.0.1091`, build `1091.1`, BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh` och background mode `fetch`.
- Ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är osignerad och inte direkt installerbar utan giltig signering/provisionering.

### Filer och verifiering
- Skapade `docs/CI-1091-VERIFICATION.md`.
- Uppdaterade `docs/DEVELOPMENT_LOG.md`.
- Ingen appkod ändrades. Artifact laddades ned, hashberäknades och inspekterades lokalt.
- Ingen fysisk iPhone-testning är utförd. N01–N12 och faktisk bakgrunds-/notisleverans återstår.

### Git och nästa steg
- Branch: `feature/frost-notification-audit`.
- Byggd commit: `79e5c0bdd32d08f3a49e75f8c0b5361860f4619a`.
- CI #1091 verifierar dokumentationscommitten; nästa dokumentationscommit får en egen CI-körning.
- PR #1 hålls öppen som Draft och mergas inte.
- Nästa blockerare är signerad installation. Utred sideloading med befintlig Windows/FlareStore-miljö och giltigt Apple-ID eller Apple Developer-provisionering innan signeringssteg byggs in i CI.

---


Senast uppdaterad: 2026-11-29  
Arbetsgren: `feature/frost-notification-audit`

Det här dokumentet är projektets löpande tekniska logg. Uppdatera det vid varje relevant ändring, byggfel, verifiering och användartest. Skilj alltid på sådant som är **byggt**, **kompilerat**, **testat på enhet** och **ännu inte verifierat**.

## Projektmål och ramar

- Native iOS-väderapp byggd med SwiftUI.
- Ska fungera för platser i hela Sverige, inte enbart Hudiksvall.
- Byggs med XcodeGen och GitHub Actions på macOS-runner.
- CI producerar en osignerad IPA. Den kan inte installeras direkt på iPhone utan giltig signering och provisioning profile.
- Utvecklingsmiljö: användaren saknar för närvarande Mac och Apple Developer-konto; test sker via PC och sideload/signering där det är möjligt.
- XCTest-svit för frost- och notislogik finns och körs i GitHub Actions. En grön CI-build bekräftar de automatiserade testerna, kompilering och paketering – inte att alla funktioner fungerar på fysisk iPhone. Separat UI-testsvit och fysisk enhetsverifiering är inte bekräftade.
- Appens befintliga appikon ska bevaras. Inga demo-/låtsasdata ska introduceras.

## Användarrapporterade problem

Följande problem har rapporterats vid test och ska följas tills de verifierats lösta på enheten:

1. Frostnotiser kommer dubbelt eller upprepas.
2. Notiser upplevs komma endast när appen är öppen.
3. Molnlagret visas som en stor sammanhängande klump och upplevs flytta sig med kartan.
4. Nederbördslagret blinkar eller försvinner tillfälligt.
5. Nederbördstyp behöver vara tydligare än enbart färg.
6. Förklarings-/legendkortet längst ned tar onödigt mycket plats.
7. Radartidslinjens reglage ligger för långt ned; användaren tappar kartkontext när hen behöver scrolla.
8. Tidigare rapporter omfattade även problem med avstånd/safe-area högst upp på skärmen.

## Ändringar i build #379

**GitHub Actions:** [Build #379](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/43917457956)  
**Run ID:** `43917457956`  
**Commit:** `68c6e4c00962fb50afdf3bb1aa5a0ad7f6d8458e`  
**Status:** Slutförd med resultat `success` den 2026-11-16.

### Radar och kartlager

- Radarkartans höjd ändrades från 430 till 340 punkter.
- Tidslinjens kontroller flyttades till direkt under kartan.
- Den tidigare tidslinjesektionen längre ned togs bort.
- Nederbördslegendens symboler byttes till tydligare SF Symbols.
- Molnlagret använder en beständig MapLibre-shapekälla som uppdateras i stället för att tas bort och skapas om vid varje uppdatering.
- Molnprover förankras vid provens geografiska koordinater; punktstorlek, opacitet och oskärpa reducerades.
- Regn, snö och blandad nederbörd har separata källor/lager med tydligare markörer, vit kontur och lägre oskärpa.
- Identiteter för moln- och nederbördsdata används för att undvika onödiga lageruppdateringar.

### Frostnotiser

- Prognoshorisonten för notisschemaläggning utökades från 6 till 24 timmar.
- Prognosbaserad frostnotis använder datumstämpel per lokal kalenderdag i stället för timstämpel, för att minska upprepningar under samma dag.
- Inkorgsvyn fick deduplicering av levererade respektive väntande frostnotiser.

### Kompileringsfel och korrigeringar under arbetet

- Build #375 misslyckades efter ändringar kring bakgrundsuppdatering och projektkonfiguration.
- Ett extra avslutande klammerparentes i `RadarMapView.swift` korrigerades.
- En bakgrundsprognosfunktion som anropade en tjänst/metod som inte fanns i projektets aktuella API togs bort.
- Registrering och konfiguration för den ofärdiga bakgrundsuppdateringen togs bort.
- En fristående `VADER/Info.plist` lades till under felsökningen men används inte av den nuvarande projektkonfigurationen; kontrollera och städa bort den om den inte behövs.
- Build #379 slutfördes därefter med lyckad CI-kompilering och paketering.

## Viktig teknisk begränsning: notiser när appen är stängd

- En redan schemalagd lokal iOS-notis kan levereras även när appen är stängd.
- Appen har i nuläget **inte** en fungerande implementering av schemalagd bakgrundshämtning av prognoser. Försöket togs bort eftersom det använde en inkompatibel/otillgänglig service-hook.
- iOS Background App Refresh är dessutom best-effort och kan inte garantera att appkod körs vid en exakt tid.
- Därför måste prognosen hämtas och lokala notiser schemaläggas medan appen har möjlighet att köra. Kontrollera när prognosuppdatering och notisschemaläggning sker, samt hur många väntande notiser som faktiskt finns.
- Påstå inte att notiserna fungerar i stängt läge förrän det verifierats med väntande lokala notiser på en fysisk iPhone.

## Status efter build #379

### Byggt och CI-verifierat
- Radarvyns tidslinje har flyttats.
- Kartlagrens uppdateringsstrategi har ändrats.
- Frostnotisernas datumidentitet och inkorgens grundläggande deduplicering har ändrats.
- CI-build #379 är grön.

### Inte verifierat på fysisk enhet
- Att molnlagret nu ser geografiskt korrekt ut och inte upplevs som en enda stor klump.
- Att nederbördslagret inte längre blinkar.
- Att regn/snö/blandat är tillräckligt tydligt.
- Att tidslinjens nya placering fungerar bra på olika iPhone-skärmstorlekar.
- Att frostnotiser inte längre dubbleras i alla kombinationer av aktuell temperatur, prognos, väntande notiser och redan levererade notiser.
- Att lokala notiser faktiskt levereras när appen är stängd.

## Frostfix – uppföljning efter build #380

**Utgångsläge:** Build #380 slutfördes med resultat `success` den 2026-11-16. Den bekräftar kompilering och paketering av dokumentationsändringen, inte enhetstest.

### Rotorsak som hittats i koden

- Aktuell frost och prognosfrost hade olika notis-ID:n: `.frost.current.yyyyMMdd` respektive `.frost.yyyyMMdd`.
- Prognosens dagsmängd startade tom även när aktuell frost redan var aktiv. Samma plats och dag kunde därför ge både en omedelbar notis och en prognosnotis.
- När aktuell temperatur blev inaktuell kunde en redan schemalagd aktuell frostnotis bevaras samtidigt som prognosnotisen återskapades.
- Inkorgens tidigare deduplicering använde två separata mängder för levererade respektive väntande notiser. Samma frostvarning kunde därför synas i båda avsnitten.
- Dessutom var interpoleringen i dedupliceringsnyckeln felaktigt escapad i Swift-strängen, så nyckeln riskerade att bli en bokstavlig sträng i stället för plats och dag.

### Ändringar genomförda

- `WeatherNotificationScheduler.swift`: dagens lokala kalenderdag markeras som redan täckt av frost när aktuell frost är aktiv **eller** när en aktuell frostnotis redan har schemalagts för dagen. Prognosloopen skapar då inte en andra frostnotis för samma dag.
- Kommentar om prognoshorisonten uppdaterades så att den inte felaktigt anger sex timmar.
- `NotificationInboxView.swift`: levererade och väntande notiser använder nu en gemensam dedupliceringsmängd. Levererad notis prioriteras framför väntande notis för samma plats/dag.
- Frostnyckeln använder korrekt Swift-interpolering.

### Commits

- `7dcfca4d0fdb4bd67a974f0236a0e78e06f606aa` – schemaläggningslogik.
- `6fc3435f0a008e06345d039a7fd6dedfb5a0c770` – inkorgens gemensamma deduplicering.

### Verifieringsstatus

- Källkod uppdaterad på `feature/frost-notification-audit`.
- CI för dessa ändringar inväntar körning/slutresultat.
- Inte testat på fysisk iPhone ännu. Testa särskilt: aktuell temperatur under frostgränsen, inaktuell temperatur med redan schemalagd aktuell frostnotis, prognosfrost senare samma dag samt kombinationen levererad + väntande notis.
- Kontrollera att olika bevakade platser fortfarande får separata notiser; dedupliceringen ska endast gälla samma plats och lokala kalenderdag.

## Nästa åtgärder

1. Granska frostlogiken så att aktuell frost och prognosfrost för samma plats och kalenderdag inte kan skapa två notiser med olika identifierare.
2. Dela en gemensam dedupliceringsmängd mellan levererade och väntande frostnotiser i inkorgen, så att samma plats/dag inte visas två gånger.
3. Granska hur väntande lokala notiser bevaras och ersätts när prognosen uppdateras.
4. Spåra hela flödet från prognoshämtning till `UNUserNotificationCenter.add`; lägg gärna till diagnostik för senaste schemaläggning och antal väntande notiser.
5. Testa molnlagrets geografiska förankring, täthet och beteende vid panorering/zoom.
6. Testa nederbördslagren för blinkning och uppdateringsstabilitet.
7. Testa tidslinjen och layouten på fysisk iPhone.
8. Dokumentera varje test med enhet/iOS-version, steg, förväntat resultat, faktiskt resultat och eventuell skärmbild/logg.

## Statusfärger för vädervakter och startsidans riskindikator – 2026-11-16

### Genomförda kodändringar

- VaktView.swift: vädervakternas kort har nu neutral bakgrund i stället för att hela kortet färgas grönt när bevakningen är aktiverad.
- Aktiverad/avstängd bevakning visas separat från prognosrisk: grön status betyder att bevakningen är på, grå betyder avstängd och orange visar upptäckt risk.
- En officiell röd SMHI-varning får röd riskstatus. Övriga prognosrisker visas orange; en vanlig prognosrisk får alltså inte felaktigt samma allvarlighetsfärg som en röd myndighetsvarning.
- En kompakt förklaring har lagts till under bevakningskorten med betydelsen av grönt, orange, rött och grått. Den förklarar också att en aktiverad bevakning inte betyder att en risk redan har upptäckts.
- ContentView.swift: startsidan har fått en diskret statusrad med färgprick och kort text. Den visar röd vid officiell röd SMHI-varning, orange vid upptäckt risk, grön när tillgänglig prognos inte visar någon av de kontrollerade riskerna och döljs när timprognos saknas.
- Statusraden är tryckbar och öppnar fliken Vädervakter.

### Viktig teknisk notering

- Startsidan räknar för närvarande ut riskindikatorn separat från VaktDashboard. De viktigaste trösklarna används, men riskberäkningen är ännu inte extraherad till en gemensam regelmotor. Nästa kodgranskning bör samla logiken så att startsidan och bevakningskorten aldrig kan visa motstridiga riskbedömningar.
- Färgerna beskriver två olika dimensioner: om bevakningen är aktiverad och om prognosen visar risk. Därför kan en avstängd bevakning fortfarande visa en separat orange riskmarkering.

### Verifieringsstatus

- Build #383 (43939629418) för föregående frostfix och dokumentation slutfördes med success.
- De nya statusfärgerna och startsidans indikator har committats efter build #383. Ny CI-build måste verifieras innan ändringarna betraktas som kompilerade.
- Inte testat på fysisk iPhone. Kontrollera särskilt att statusraden inte tränger undan plats-/väderinformationen, att tryck navigerar till Vädervakter, att röd endast används för röd SMHI-varning och att risk/status visas korrekt när en bevakning är avstängd.

## Gemensam regelmotor för riskbedömning – 2026-11-16

### Ändring

- WeatherModels.swift: infört WeatherRiskAssessment.evaluate(...) som gemensam källa för riskerna regn, snö, åska, vind, frost/halkrisk och officiell SMHI-varning.
- Samma sex timmars prognoshorisont och samma nederbörds-, vind- och frosttrösklar används nu av startsidans statusindikator, Vädervakternas kort och sammanfattningen på startsidan.
- Röd status härleds centralt och används endast när en aktiv officiell SMHI-varning har röd nivå. Övriga upptäckta risker ger orange status.
- Startsidan döljer indikatorn om det saknas timprognosdata, så frånvaro av data inte misstas för grönt/lugnt väder.
- Vädervakternas detaljerade förklaringar behålls; själva riskbeslutet kommer från den gemensamma bedömningen.

### Kvarstående granskning

- Kontrollera att SMHI:s lagrade nivåvärden konsekvent innehåller igenkännbara nivånamn (röd/red, orange etc.).
- Kontrollera trösklarna mot aviseringsmotorn och säkerställ att bevakningskort, startsidesammanfattning och notisschemaläggning inte driver isär.
- Frost/halkriskens förklarande text beräknas fortfarande lokalt i VaktView, medan själva riskflaggan kommer från den gemensamma regelmotorn. Nästa refaktor bör låta även detaljorsaken komma från samma bedömningsresultat.

### Verifieringsstatus

- Kod och dokumentation uppdaterade på feature/frost-notification-audit.
- CI för den samlade regelmotorändringen ska verifieras separat.
- Ingen fysisk iPhone-testning genomförd ännu.
- Testfall: regn på gränsvärde, snö på gränsvärde, vind/byvind på gränsvärde, frost dag/natt, fukt nära nollgradigt, aktiv SMHI-varning med röd nivå, annan SMHI-varning, tom timprognos och risk när respektive bevakning är avstängd.

## Arbetsregel för kommande ändringar

Varje arbetsomgång ska dokumentera:
- datum och berörd version/build,
- berörda filer och tekniska ändringar,
- användarrapporterade buggar,
- rotorsak när den är känd (annars markera som hypotes),
- bygg-/kompileringsresultat,
- enhetstester och manuella tester separat,
- kvarstående risker och nästa steg.

Ändra inte status från “byggt” till “löst” förrän relevant funktion har verifierats. En lyckad CI-build är inte samma sak som ett godkänt användartest.


## Frostbedömning och notifieringsregler – uppföljning 2026-11-16

- Build #394 (run 43949248526, commit 49bcb79c832513261add6f62af61daacdec51d1d) slutfördes med `success`: gemensam riskmotor kompilerar och osignerad IPA paketerades.
- Frostvakten använde tidigare samma beräkningsmönster i både `WeatherRiskAssessment` och `VaktDashboard`, men detaljkortet räknade ut första frostdygnet och fukt nära noll separat. Detaljvärdena flyttas nu till resultatet från riskbedömningen så att status och förklaring har samma källa.
- Aviseringsmotorn använder samma risktrösklar för regn (40 % eller 0,3 mm), snö (40 % eller 0,2 mm), vind (15 m/s byvind eller 11 m/s medelvind), åska och frost (1 °C nattetid, 0 °C dagtid). Notiserna har avsiktligt 24 timmars horisont medan skärmens sammanfattning använder 6 timmar; det är en skillnad i framförhållning, inte i tröskelvärden.
- Halknotisen har ett separat säkerhetsvillkor: fukt/nederbörd nu eller inom tre prognostimmar, alternativt underkyld nederbörd. Detta motsvarar riskmotorns halkbedömning, med notifieringens övergångs-/dedupliceringslogik ovanpå.
- Fysisk enhetstestning återstår. Verifiera särskilt att detaljtexten för frost/halkrisk överensstämmer med statusen och att aviseringar inom 24 timmar inte ger falska förväntningar om att samma risk måste visas i 6-timmarssammanfattningen.


## CI-fel och korrigering – 2026-11-17

- Build #397 (`43950797835`) nådde Swift-kompileringen men misslyckades i `VADER/WeatherModels.swift:101` eftersom den tidigare lokala variabeln `wetNearFreeze` hade ersatts av `wetNearFreezeHour`, medan returvärdet fortfarande refererade till den borttagna variabeln.
- Korrigerat frostflaggan så att den använder `wetNearFreezeHour != nil`. Det behåller den avsedda gemensamma riskbedömningen och tar bort kompileringsfelet.
- Ny CI-byggning behöver verifiera korrigeringen. Ingen fysisk enhetstestning är utförd.


## Prognosdatakvalitet och tidszonssäkring – 2026-11-17

- Open-Meteo-hämtningen avvisar nu svar där obligatoriska aktuella mätvärden saknas/är ogiltiga eller där någon av de sex timvisa riskserierna är kortare än tidsserien. Saknade värden får inte längre tyst bli 0 och därmed se ut som vindstilla eller nederbördsfritt väder.
- Dagliga prognosserier valideras mot antal datum innan de visas; ofullständiga dagsvärden ska inte fyllas med nollor.
- Starttimmen avrundas i API-platsens tidszon. Riskbedömning, vaktfilter och notifieringsschema tolkar prognosernas lokala tidsstämplar med Europe/Stockholm, vilket är rätt tidszon för appens svenska orter även om telefonen befinner sig i en annan tidszon.
- Notisschemaläggaren sorterar timprognosen kronologiskt och halkans tre-timmarsfönster kräver nu ett tidsavstånd mellan 0 och 3 timmar; en timme i fel ordning kan inte längre räknas som framtida fukt.
- Detta är kodgranskning och defensiv validering, inte bevis på API-tillgänglighet eller fysisk enhetstest. Vid ofullständigt Open-Meteo-svar visas hämtningsfel i stället för en falskt lugn prognos; tidigare cache kan fortfarande finnas kvar och statusen måste därför läsas tillsammans med senaste uppdatering.

### Återstående verifiering

- Granska SMHI-tjänstens geografiska täckning och felhantering separat; koordinatbaserad kontroll av vald/bevakad plats är inte samma sak som en nationell varningsöversikt.
- Lägg till testbar risklogik/testmål och kör gränsvärdestester för regn, snö, vind, frost och halka.
- Fysisk iPhone-testning av radar, notiser, behörigheter, bakgrundsbeteende och layout återstår.


## Vädervakter, nederbördstyp och radarfokus – 2026-11-17

- Användartest på iPhone visade upprepade frost-/halkkort med samma riskbeskrivning men olika prognostider (bl.a. 17:00 och 20:00). Detta är förenligt med att halkrisken kan försvinna en prognostimme och sedan återkomma; den tidigare övergångsdetekteringen kunde då skapa en ny avisering.
- Gemensam prognoshorisont ändrad till 8 timmar för både skärmens riskbedömning och lokala prognosaviseringar (WeatherWatchRules).
- Notisschemaläggaren deduplicerar nu per risktyp över hela åttatimmarsfönstret. En risktyp ger högst en prognosavisering per plats och schemaläggningsomgång, även om timserien har korta luckor. Aktuell frostnotis förblir separat och säkerhetskritisk.
- Molnlagret har tagits bort från de synliga radarkontrollerna. Fokus ligger på nederbördsradar, vind och nederbördstyp.
- Korrigerat klassificeringsfel i Open-Meteo-fältet: väderkoderna 80–82 (regnskurar) räknades tidigare in i snöintervallet 71–86. Snö klassificeras nu med 71–77 och 85–86; 80–82 går till regn.
- Nederbördstypens kartpunkter är fortsatt modellbedömningar från Open-Meteo, inte en direkt klassificering av radarbildens pixlar. Blandad nederbörd kräver samtidig regn-/skur- och snöindikering i modellvärdena.
- Radarproblemet är INTE verifierat löst. Senaste iPhone-bilden visar RainViewer som aktiv reservkälla; separat test av SMHI-bildhämtning, RainViewer-rasterlager, kartpositionering och bildruteväxling återstår.
- Kodändringar: WeatherModels.swift, WeatherNotificationScheduler.swift, RadarMapView.swift.
- Commitkedja: 80679b2 (8 h horisonter), 3f4f1cb (deduplicering), 8b22c5c (molnkontroll bort + korrigerad nederbördstyp).
- CI och ny IPA inväntar verifiering. Fysisk iPhone-testning återstår.

- 2026-11-17 uppdaterades platsens aktuella nederbördstext till att även läsa Open-Meteos `rain`, `showers` och `snowfall`. Mängderna prioriteras framför generell väderkod för att kunna skilja regn, snö och blandad nederbörd; WMO-kod används som reserv när mängderna är noll. Detta är fortfarande en modellbedömning, inte radar-pixelklassificering. Kompilering av denna senaste ändring återstår.

- Nederbördsikonen följer nu även den nya klassificeringen: blandad nederbörd får slask-/blandikon och duggregn får egen symbol.


## Tidszonssäkring för prognosaviseringar – 2026-11-17

- WeatherNotificationScheduler.swift använder nu Europe/Stockholm konsekvent för frost-dagens jämförelse, datumstämpel i notis-ID, alertDay-metadata och kalenderkomponenterna som skickas till UNCalendarNotificationTrigger.
- NotificationInboxView.swift använder samma svenska kalenderdygn när frostnotiser dedupliceras mellan levererade och väntande aviseringar.
- Syftet är att en svensk prognosplats ska behålla samma lokala kalenderdag och aviseringsklockslag även om telefonens systemtidszon är en annan.
- Kodändringarna är committade men ännu inte CI-kompilerade eller testade på fysisk iPhone. Kontrollera särskilt övergången över svensk midnatt, vinter-/sommartid och enhet med annan systemtidszon.


## SMHI-datumvalidering – 2026-11-17

- SMHIWarningService avvisar nu varningsområden där starttiden saknas eller inte kan parsas. Tidigare användes `.distantPast` som reserv, vilket kunde göra en varning med trasigt datum till synes aktiv och därmed utlösa en omedelbar notis.
- Giltig starttid krävs nu innan varningsområdet tas med i aktiv/kommande-listan och notifieringsflödet. Detta är en defensiv datavalidering; kontrollera verkliga SMHI-payloads så att formatet täcks av parserns ISO-8601-varianter.
- Ändringen är committad men ännu inte CI-kompilerad eller testad mot live-API på enhet.


## Halkriskens tidsfönster – 2026-11-17

- WeatherRiskAssessment räknar nu föregående nederbörd som relevant för halkrisk endast när den faktiska prognostiden ligger inom de senaste tre timmarna före den kalla timmen.
- Tidigare användes de tre föregående prognosraderna, vilket kunde motsvara längre än tre timmar om prognosserien innehöll luckor. Bedömningen använder nu parsade datum/tider och ett strikt intervall större än 0 och högst 3 timmar.
- Ändringen gäller riskbedömningen som visas i vakt-/vädergränssnittet. Notisschemaläggaren har sedan tidigare motsvarande kontroll av faktiskt tidsavstånd.
- Kodändringen är committad. CI-kompilering, syntetiska gränsvärdestester och fysisk iPhone-verifiering återstår.


## SMHI-sluttid och aktivstatus – 2026-11-17

- Varningsområden med en angiven sluttid måste nu ha en giltig sluttid som inte redan passerat. Ett felaktigt datum avvisas i stället för att varningen riskerar att ligga kvar som aktiv.
- Aktivfiltreringen kräver nu uttryckligen en parsbar starttid och använder inte längre `.distantPast` som reserv. Det kompletterar valideringen i själva SMHI-parsern.
- SMHI-varningar med saknad sluttid tillåts fortfarande, eftersom API:t kan sakna ett sådant värde; om sluttid anges måste den däremot vara giltig.
- Ändringen är committad. Verifiering mot verkliga SMHI-payloads, CI och iPhone återstår.


## SMHI-notisidentifierare vid innehållsuppdatering – 2026-11-17

- Notisidentifieraren byggs nu från en deterministisk kompakt hash av varningsområdets ID, allvarlighetsgrad, rubrik och starttid samt aktuell notifieringsepok.
- Tidigare byggdes identifieraren av varnings-ID, nivå och starttid men inte rubrik. Om SMHI ändrade rubriken utan att ändra övriga fält kunde en gammal väntande notis därför felaktigt räknas som den nya versionen och uppdaterad text utebli.
- Den nya identifieraren gör att ändrad rubrik eller nivå får ett nytt väntande-notis-ID. Stale-rensningen tar samtidigt bort den äldre väntande varianten.
- Hashen är en stabil FNV-1a 64-bitars identifierare för notis-ID, inte en säkerhets- eller integritetsfunktion.
- Kodändringen är committad. Kompilering och test av ändrade varningar mot iOS-notiskön återstår.


## SMHI-signaturer och dubbletter i varningsområden – 2026-11-17

- SMHI-notissignaturer äldre än 90 dagar gallras nu från aktörens minne och den persistenta signaturlistan. Signaturer med okänt/äldre format behålls försiktigt för att undvika oavsiktliga återaviseringar.
- Gallringen görs tidsbaserat och inte genom att ersätta hela mängden med senaste nätverkssvarets varningar. Därmed kan en långsammare, äldre refresh inte radera en nyare lyckad notifieringsclaim.
- Samma SMHI warning-area-ID returneras nu högst en gång även om payloaden innehåller upprepade områdesposter. Resultatet sorteras deterministiskt efter allvarlighetsgrad, starttid och ID.
- Notis- och områdesändringarna är pushade. Kompilering och verklig SMHI-payload-/iOS-notistestning återstår.


## Strikt validering av SMHI GeoJSON – 2026-11-17

- SMHI-geometrins koordinatringar valideras nu innan både punkt-i-polygon och avståndsberäkning används.
- Varje position måste innehålla numerisk longitud/latitud, båda värdena måste vara ändliga och ligga inom giltiga geografiska intervall.
- En felaktig vertex gör att hela ringen/geometrin avvisas. Tidigare kunde en saknad koordinat tyst ersättas med 0,0 i punkt-i-polygon-testet, vilket riskerade felaktiga varningsträffar.
- Polygon och MultiPolygon använder nu samma validerade geometri för både innanför-test och närhetskontroll; hål i polygoner fortsätter att exkluderas från själva varningsytan.
- Kodändringen är committad. CI-kompilering och test mot riktiga SMHI-payloads återstår. Den befintliga 75 km-närhetsgränsen för marina områden är oförändrad och behöver fortsatt separat geografisk utvärdering.
## Grafiskt lager för nederbördstyp – 2026-11-17

- Nederbördstypens 25 geografiskt placerade Open-Meteo-modellpunkter visas nu som större, mjukt tonade områden i stället för små isolerade punkter.
- Regn, snö och blandad nederbörd behåller separata färger/lager. Kartans radarbilder är fortsatt ett separat observationslager.
- Lageridentiteten inkluderar nu nederbördsmängden, så stil-/datakällan uppdateras även när intensiteten ändras men klassificeringstypen förblir densamma.
- Detta är en visuell interpolation/utbredning av glesa modellpunkter, inte en högupplöst nederbördskarta eller klassificering av radarbildens pixlar. Fysisk iPhone-granskning krävs för att bedöma om utbredningen blir lagom och inte överdriver täckningen.
- Kodändringen är committad; CI-kompilering och kartkontroll på enhet återstår.

## Radar-justering och RainViewer-attribution – 2026-11-17

- Build #444 (run 44082008257, commit 6a7d4a18c84aaf8082010b5bb0709df038055281) slutfördes med `success`. iOS-appen kompilerades, osignerad IPA paketerades och artefakten `Regnvakt-unsigned-IPA` laddades upp (4 541 705 byte; SHA-256 `6ee38744b86c6f09e8cc74cf9a3c7dd8a706f847bfa75282d4040b80cadc32c6`). Artefakten löper ut 2026-12-01.
- Nederbördstypens kartmarkeringar justerades i samma commit till radie 14, opacitet 0,38 och blur 0,88 för att minska överlappning och låta baskartan synas bättre.
- Radarens leverantörsrad kompletteras nu med den synliga länken `Weather data by RainViewer` när RainViewer är aktiv reservkälla. Attributionen döljs för SMHI samt när vind-/molnvisning används.
- Attributionen är committad separat efter build #444 och behöver en egen CI-kompilering.
- Ingen fysisk iPhone-verifiering är utförd. Kontrollera att länken syns endast för RainViewer, går till RainViewer-webbplatsen och inte tränger undan kartans övriga attribution eller kontroller.



## Radaruppspelning och platsavläsning – 2026-11-17

- Platsavläsningen för RainViewer hämtar en separat kartplatta och analyserar pixlar runt vald koordinat. Den kontrollen kördes tidigare för varje vald radarbild, även under automatisk uppspelning med 1,5 sekunders intervall.
- Platsavläsningen hoppas nu över medan uppspelningen pågår och körs igen när användaren pausar. Manuell bildnavigering och vanlig uppdatering behåller platsavläsningen.
- Ändringen minskar onödiga nätverksanrop under animering och minskar risken för att långsamma platskontroller överlappar. Själva radarens kartlager och bildruteväxling ändras inte.
- CI-kompilering och fysisk iPhone-kontroll återstår.


## Skydd mot inaktuella radaravläsningar – 2026-11-17

- Build #448 (run 44087979106, commit 4c5d6d58a9a38ce5489b3b71124ab47eab300baa) slutfördes med `success`: iOS-enhetsbygget kompilerades, osignerad IPA paketerades och artefakten `Regnvakt-unsigned-IPA` laddades upp (4 545 496 byte; SHA-256 `427cef52f2ed8c8b30e82f40d00b9607d17d60408472185bdaecc5ce9dae861b`). Artefakten löper ut 2026-12-01 13:04 UTC.
- RadarMapView.swift: varje RainViewer-platsavläsning får nu ett unikt request-ID och fångar bildrutans ID samt koordinatnyckeln innan nätverksanropet.
- Resultat och felstatus får bara uppdateras om förfrågan fortfarande är den senaste, samma bildruta och koordinat är valda och uppspelningen inte har startat. Byte av bildruta eller koordinat invaliderar en pågående avläsning direkt.
- Detta skyddar gränssnittet mot sena svar från äldre nätverksanrop. Själva radarplattans rendering och bildruteväxling ändras inte.
- Kodändringen är committad. CI-kompilering återstår; fysisk iPhone-verifiering av snabb bildruteväxling, panorering och pausad uppspelning krävs innan beteendet betraktas som verifierat.


## Invalidering av platsavläsning vid radaruppspelning – 2026-11-17

- Build #450 (run 44092547270, commit a18fa7cbfe9ce61383b06661b6bf18315d1e16ae) slutfördes med `success`: iOS-enhetsbygget kompilerades, osignerad IPA paketerades och artefakten `Regnvakt-unsigned-IPA` laddades upp (4 547 142 byte; SHA-256 `2c1b591aee228cf6f2106acfbe28e9e0b4a8c24cd4f55f5e0d7355848b40e9df`). Artefakten löper ut 2026-12-01 13:28 UTC.
- Uppföljande granskning identifierade ett kompletterande kantfall: en platsavläsning som startat före uppspelning kunde fortfarande bli aktuell igen om användaren hann pausa efter att tidslinjen gått vidare.
- RadarMapView.swift invaliderar därför nu pågående platsavläsningar direkt när uppspelning startar. När uppspelningen pausas görs en ny avläsning för aktuell bildruta och koordinat.
- Detta är en defensiv komplettering till request-ID-kontrollen. Fysisk iPhone-testning av snabb uppspelning, paus och bildrutevarvning återstår.


## Skydd mot inaktuella modellresultat i radarkartan – 2026-11-17

- Lade till separata request-ID:n för nederbördstyp från Open-Meteo och närprognos från MET Norway.
- När kartans valda koordinat ändras ogiltigförklaras båda pågående begärandena direkt. Ett sent svar från föregående plats får därmed inte skriva över den nya platsens värden.
- Båda hämtningarna kontrollerar begärandets identitet och koordinat efter nätverksanropet samt före uppdatering av gränssnittet.
- Nederbördstypen kräver nu giltig temperatur och WMO-väderkod. Saknade temperaturvärden ersätts inte längre med 0 °C och kan därför inte ge en falsk klassificering.
- Ogiltiga/icke-finita nederbörds- och närprognosvärden filtreras bort i stället för att visas.
- Ingen fysisk iPhone-verifiering är utförd. CI-resultat inväntas för denna commit.

## Återställd projektstruktur och verifierad IPA – 2026-11-17

- Commit 3fb72168e57fbf0affd4d24b4dda74f2153381a7 återställde den kompletta projektstrukturen från senast kompletta byggbara snapshot och behöll senaste radarändringarna i RadarMapView.swift, CI-workflow och utvecklingsloggen. Trädet innehåller åter AppIcon.svg och project.yml.
- Build #452 (run 44109148542) nådde Swift-kompilering men misslyckades på grund av dubbla `@MainActor`-attribut på `refreshPrecipitationType()` i RadarMapView.swift. Felet var ett kompileringsfel; IPA skapades inte.
- Commit 22677d95e4fff2273f1e498cac49550bac69c67b tog bort den dubbla attributmarkeringen.
- Build #453 (run 44111422700) slutfördes med `success`: Xcode-projektet genererades, iOS Release kompilerades, osignerad IPA paketerades och artefakten `Regnvakt-unsigned-IPA` laddades upp.
- Artefakt: 4 549 465 byte. SHA-256: `6d3501d7459d41eb32ff3cd2ae86c356e5820ddc5cde65a1b89c6d6a426cd256`. Artefakt-ID 14340373438. Utgångsdatum 2026-12-01 15:16 UTC.
- Detta verifierar CI-kompilering och paketering, inte installation eller funktion på fysisk iPhone. Testa särskilt SMHI-bildrutor, RainViewer-reserv, platsavläsning, uppspelning/paus, panorering och lagerövergångar på enheten.


## Dubbletter i aviseringsinkorgen, SMHI-symbol och lättare vindrendering – 2026-11-17

- Aviseringar för samma prognoshändelse grupperas nu efter vakttyp, plats och händelsetimme. Förändrad sannolikhet eller text vid en prognosuppdatering skapar inte längre ett extra kort för samma regnhändelse.
- SMHI-vakten får en egen tydlig varningstriangel med SMHI-ordmärke i kortets ikonruta. Varningens allvarlighetsfärg behålls.
- Vindfältets Canvas-rendering har sänkts från 30 till 15 uppdateringar per sekund. Det beräknade interpolationsfältet har minskats från 36×28 till 20×16 celler och antalet partiklar från 132 till 76. Avsikten är att minska CPU-arbetet och visuellt släp på iPhone utan att ta bort vindlagret.
- Detta är kodändringar. CI-kompilering och fysisk iPhone-kontroll av lagerbyten, Typ-lagret och vindanimationen återstår.


## Typ-läget frikopplat från radarbilder – 2026-11-17

- Typ-läget stänger nu av SMHI-/RainViewer-rasterbilden och visar endast nederbördstypens Open-Meteo-lager ovanpå baskartan. Det undviker att en radarbilderuta visuellt konkurrerar med eller skymmer modellklassificeringen.
- Kartans källrad visar uttryckligen ”NEDERBÖRDSTYP • OPEN-METEO” i detta läge, så användaren ser vilken datakälla och vilken typ av lager som visas.
- Detta är en kodmässig korrigering av Typ-lägets lagerlogik. Kompilering och kontroll av att regn/snö/blandat faktiskt syns på iPhone återstår.


## SMHI QCOMP-kontroll och nederbördstypslager – 2026-11-17

- En ny kontroll av SMHI:s officiella katalog visade att den publicerar två parallella PNG-serier: standardprodukten `RADAR_SWE_EPSG3006_...` och kvalitetskompositerade `RADAR_SWE_EPSG3006_QCOMP_...`. Appen ska använda QCOMP-serien, vilket också var det ursprungliga avsedda filnamnet.
- En tillfällig ändring som valde standardserien har därför återställts. Koden matchar åter uttryckligen `RADAR_SWE_EPSG3006_QCOMP_YYYYMMDDHHMM.png`. Den tidigare slutsatsen att QCOMP saknades var felaktig; standardserien och QCOMP-serien finns båda i katalogen.
- SMHI-bildhämtningen på enheten är fortfarande inte bekräftad. Nästa felsökningssteg är att fånga exakt HTTP-status och bildavkodningsfel från iPhone om QCOMP fortsatt fallerar.
- Nederbördstypens Open-Meteo-punkter har större, mjukare cirkelyta (36 px radie, 0,94 blur och 0,30 opacitet) för att punkterna ska kunna läsas som ett regionalt modellfält. Detta är fortfarande modellvägledning, inte observerad radar.
- Kodändringarna är committade; CI-kompilering och fysisk iPhone-verifiering återstår.


## SMHI 401 från iPhone – diagnostik av bildåtkomst – 2026-11-17

- Test på användarens iPhone visar att kataloghämtningen fungerar men att direkt hämtning av QCOMP-PNG returnerar HTTP 401. Reservkällan RainViewer fungerar samtidigt.
- Oberoende kontroll av SMHI:s publika katalog visar att QCOMP-PNG-filer publiceras. Direkt öppning av en sådan PNG via webbläsarverktyget returnerar också 401. Det styrker att felet ligger i åtkomsten till själva filresursen, inte i regex eller att filnamnen saknas.
- Ny diagnostik: bildbegäran skickas med SMHI:s webbplats som Referer och utan den tidigare specialskrivna User-Agent-strängen. Vid fortsatt fel visas även en kort, sanerad autentiserings-/serversvarshänvisning när sådan finns.
- Ingen garanti att Referer löser 401; detta är ett avgränsat test av serverns åtkomstpolicy. Om 401 kvarstår behöver SMHI:s officiella portalflöde eller en annan dokumenterad radarleverans användas i stället för att fortsätta gissa headers.
- QCOMP behålls som förstahandsprodukt. RainViewer fortsätter som reserv.


## Bekräftat HTTP 401 Basic realm från iPhone – 2026-11-17

- Användarens test av build #462 visar fortsatt HTTP 401 och autentiseringsutmaningen `Basic realm=Secured` vid hämtning av SMHI:s QCOMP-PNG. RainViewer-reserven fungerar och visar nederbörd över Hudiksvall.
- Försöket med SMHI-Referer i build #462 löste inte åtkomstfelet. Den spekulativa Referer-headern tas därför bort i nästa kodversion; vi ska inte fortsätta lägga till obekräftade headers.
- SMHI:s publika radar-README bekräftar att QCOMP levereras som både HDF5 (`RADAR_SWE_2KM_BALTRAD_QCOMP`) och motsvarande PNG (`RADAR_SWE_EPSG3006_QCOMP`), med ny produkt var femte minut och sex timmars tillgänglighet. PNG-bildens georeferens är SWEREF 99 TM / EPSG:3006.
- Den officiella SMHI-sidan för aktuella och historiska radarbilder erbjuder också dygnsarkiv med PNG/TIFF och femminuterssteg. Det är en alternativ officiell distributionsväg att undersöka, men en direkt, dokumenterad maskin-API-adress för arkiven är ännu inte fastställd.
- HDF5 är ett möjligt alternativt format men kräver korrekt ODIM_H5/metadata-avkodning och georeferering; ingen sådan parser är implementerad eller verifierad i appen.
- QCOMP behålls som önskad SMHI-produkt. RainViewer förblir fungerande reserv. Nästa steg är att undersöka den officiella arkiv-/öppna-dataingången innan ytterligare nätverkskod skrivs.


## Stabiliserad live-radarleverantör – 2026-11-17

- Beslut: RainViewer används som aktiv live-radarkälla tills SMHI erbjuder en verifierad offentligt åtkomlig bild-/tile-endpoint för appklienter.
- Underlaget är användarens upprepade iPhone-test av build #461/#462: SMHI:s QCOMP-PNG returnerar HTTP 401 med `WWW-Authenticate: Basic realm=Secured`. Referer-testet i build #462 ändrade inte utfallet. RainViewer-manifest och kartplattor fungerar.
- Radarens ordinarie laddning försöker därför inte längre SMHI först. Det tar bort en onödig timeout/401 på varje uppdatering och undviker att användaren får ett felkort när reservkällan i praktiken är den fungerande källan.
- Kartans källmärkning fortsätter att visa `RADAR • RAINVIEWER`. SMHI QCOMP behålls som undersökningsspår men ska inte återaktiveras förrän en offentlig leveransväg har verifierats från iPhone/CI utan autentisering.
- SMHI:s officiella dygnsarkiv erbjuder PNG/TIF ZIP-filer för historiska bilder med femminuterssteg; det är lämpligt för eventuell separat historikfunktion men inte en verifierad direkt live-feed. HDF5 kräver en korrekt parser och georeferering och införs inte utan testdata och validering.
- RainViewer är enbart historisk radar i den nuvarande manifestmodellen (`radar.past`); ingen nowcast eller framtida nederbördsprognos ska utlovas. Prognos/Typ-lager fortsätter vara separata modellprodukter.
- CI-kompilering och fysisk iPhone-verifiering av den nya källprioriteringen återstår.


## Källinformation anpassad till aktiv RainViewer-drift – 2026-11-17

- Uppdaterade informationsdialogen så den inte längre påstår att SMHI används i första hand. Den anger nu RainViewer som aktiv källa och skiljer tydligt på observerad radar och modellbaserad nederbördstyp.
- Uppdaterade feltexten när radarmanifestet inte kan hämtas. Den nämner inte längre SMHI som en aktiv reservväg i det normala flödet.
- Detta är en text-/felhanteringskorrigering efter beslutet att använda RainViewer som primär live-radarkälla tills en öppet åtkomlig SMHI-leverans har verifierats.


## Korrekt källstatus och RainViewer-tidslinje – 2026-11-17

- Radarfoterns källtext anger nu `Radar: RainViewer • historik` när RainViewer används. Den kallas inte längre reservradar efter att den blivit aktiv primärkälla.
- RainViewer-manifestet som appen använder exponerar `radar.past`; appens tidslinje är därför historiska/observerade bildrutor och ska inte beskrivas som en framtidsprognos.
- Tidslinjen fortsätter använda tillgängliga bildrutor i stigande tidsordning, med senaste bildrutan vald initialt. Uppspelningen stegar genom dessa bildrutor; separat närprognos från MET Norway och nederbördstyp från Open-Meteo behålls som modellprodukter.
- Kod- och källtextändringen är pushad. CI och fysisk iPhone-kontroll återstår.


## Behovsstyrd hämtning av vind-/modellfält – 2026-11-17

- Radarens startflöde hämtar inte längre 25 geografiska Open-Meteo-punkter för vind/moln/nederbördstyp när användaren bara tittar på radarn.
- Fältet hämtas när användaren väljer Vind eller Typ och uppdateras vid kartförflyttning endast om ett sådant modellager är aktivt.
- Byte av vald plats uppdaterar fortfarande nederbördstyp, närprognos och radaravläsning. Vind-/modellfältet uppdateras bara när det behövs.
- Avsikten är färre onödiga nätverksanrop, snabbare start och lägre batteri-/databelastning utan att ta bort någon synlig funktion.
- CI-kompilering och fysisk iPhone-verifiering återstår.


## Parallelliserad startladdning – 2026-11-17

- Radarbilder, aktuell nederbördstyp och MET Norway-närprognos är oberoende nätverksflöden. Startvyn startar nu dessa tre laddningar parallellt i stället för att invänta varje flöde sekventiellt.
- Vind-/modellrutnätet fortsätter hämtas behovsstyrt när Vind eller Typ aktiveras.
- Målet är kortare upplevd starttid utan fler nätverksanrop eller ändrad datakvalitet. Fysisk enhetstestning och CI-kompilering krävs fortfarande.


## Vilande radarklocka när uppspelning är avstängd – 2026-11-17

- Ersatte den alltid aktiva Combine-timern (1,5 sekunders intervall) med en SwiftUI-task som bara kör medan radaranimationen är aktiv.
- När användaren pausar eller lämnar vyn avbryts vänteloopen automatiskt. Det eliminerar onödiga timerhändelser när radarn står stilla och ger tydligare livscykelhantering.
- Bildrutans takt är fortsatt 1,5 sekunder. Ingen ändring av radarens datakälla eller bildruteinnehåll.
- CI-kompilering och test av uppspelning/paus på iPhone återstår.


## 2026-11-17 — RainViewer playback cleanup
- Set RainViewer as the initial radar provider in view state, matching the only provider currently returned by the active radar service. This avoids a transient incorrect SMHI state before the first manifest response.
- Avoid invoking the legacy full-image loading path when the selected frame is a RainViewer tile frame. Frame changes continue to update the tile URL through SwiftUI state and still invalidate/update the selected-place radar inspection.
- The legacy SMHI image path remains isolated for future use only; it is not the active live radar source.
- Build verification is pending GitHub Actions runner availability. No IPA or device verification is claimed by this source change.


## 2026-11-17 — Deduplicering av prognosnotiser per händelsetimme

- Användarens iPhone-skärmbild visar två identiska regnnotiser för Hudiksvall, med samma prognostimme, sannolikhet och nederbördsmängd, levererade med två minuters mellanrum.
- Kodgranskningen visade att inkorgen redan grupperade prognoshändelser per lokal timme, men själva iOS-notisernas identifierare använde prognosdatumets exakta Unix-sekund. Om en prognosuppdatering justerade händelsetiden några sekunder/minuter kunde iOS därför behandla samma visade timhändelse som en ny notis.
- WeatherNotificationScheduler.swift använder nu svensk lokal timme (Europe/Stockholm, yyyyMMddHH) i identifieraren för vanliga prognosnotiser. Samma plats, vakttyp och händelsetimme får därmed samma ID och en uppdatering ersätter den väntande notisen i stället för att skapa en ny. Omedelbar frost och dagsbaserad prognosfrost behåller sina separata identitetsregler.
- Detta är en sannolik rotorsak som stöds av identifieringslogiken och skärmbilden; den faktiska historiska leveransvägen kan inte bevisas enbart från skärmbilden.
- Kodändringen är pushad. CI-kompilering och nytt iPhone-test återstår. Redan levererade dubbletter tas inte bort retroaktivt av ändringen.


## 2026-11-17 — Stabiliserad platsidentitet för prognosnotiser

- Fortsatt granskning av dubblettskärmbilden visade en andra möjlig källa: när telefonens GPS-position används direkt som plats-ID kan små positionsförändringar skapa flera koordinatnycklar för samma sparade/bevakade ort. Dessa nycklar ger olika iOS-notis-ID trots identiskt ortsnamn och prognosinnehåll.
- När den aktuella GPS-positionen matchar en sparad och aktivt bevakad plats schemaläggs notiser nu med den sparade platsens fasta koordinater och namn i stället för den rörliga GPS-fixen.
- Detta kompletterar timbaserad händelseidentitet i WeatherNotificationScheduler.swift. Ändringen förhindrar att nya GPS-avvikelser skapar nya identiteter för samma bevakade plats.
- Hypotesen om redan lagrade äldre koordinatnycklar är inte bekräftad mot användarens enhetsdata. Befintliga historiska dubbletter/nycklar rensas inte automatiskt av denna ändring.
- Kod pushad. CI-kompilering och iPhone-test återstår.


## 7-dagarsprognos och radarens lagerpresentation – 2026-11-17

### Ändringar
- `ContentView.swift`: varje dygnskort i 7-dagarsprognosen kan nu fällas ut. Detaljläget visar högsta/lägsta temperatur, medelvind, byvind, nederbördsrisk, total nederbörd och UV-index i samma visuella detaljnivå som övriga väderdetaljer.
- Dygnsvärdena presenteras uttryckligen som Open-Meteo-data. Timprognos har inte lagts till i 7-dagarsvyn eftersom den nuvarande modellen bara hämtar 48 timmar; längre timserier får inte fabriceras.
- `RadarMapView.swift`: RainViewer-attribution visas bara när RainViewer-rasterlagret faktiskt är aktivt. I nederbördstypläget används Open-Meteo som källa och RainViewer ska inte ta plats i samma källrad.
- Nederbördstypens modellpunkter har fått något bredare och mjukare symbolfält för att minska intrycket av isolerade små punkter. Detta är en visuell justering, inte en förbättring av modellens geografiska upplösning.

### Kvarstående radarproblem
- Användarens senaste skärmbild visar att nederbördstypslagret fortfarande ser fläckigt ut och att basemapens kontrast konkurrerar med väderlagret.
- Rotorsaken är delvis strukturell: nederbördstypen visas som 5×5 Open-Meteo-modellpunkter, inte som ett kontinuerligt radar- eller rasterfält. Att öka cirkelradien kan mildra glappen men kan inte skapa verklig upplösning mellan mätpunkterna.
- RainViewer publika API ger historiska radarplattor med 10-minuterssteg och har max zoomnivå 7; dess nuvarande publika API ska inte beskrivas som framtida radarprognos. Källa: https://www.rainviewer.com/api/weather-maps-api.html och https://www.rainviewer.com/api/transition-faq.html.
- Nästa tekniska steg bör vara att undersöka en tätare, geografiskt interpolerad Open-Meteo-visualisering eller en separat väderkartkälla med verkligt rasterstöd. Interpolering måste märkas som modellvisualisering och får inte presenteras som uppmätt radar.

### Verifiering
- Kodändringar är committade på `feature/frost-notification-audit`.
- CI-kompilering och IPA-paketering ska kontrolleras separat.
- Ingen fysisk iPhone-verifiering av den nya 7-dagarsvyn eller radarutseendet är ännu utförd.


## Tätare geografiskt modellfält för radarens väderlager – 2026-11-18

- Open-Meteo-fältet för vind, molntäcke och nederbördstyp har ändrats från 5×5 (25) till 9×9 (81) koordinater.
- Samma geografiska utbredning runt kartans mittpunkt behålls; avståndet mellan modellpunkterna minskar.
- Alla koordinater hämtas i ett samlat multi-location-anrop. Resultatstatusen visar nu 81 punkter och hanterar partiella svar.
- Detta ska ge ett tätare visuellt underlag och minska glappen mellan nederbördstypspunkter. Det är fortfarande modellbaserad interpolation/visualisering och inte en radarprodukt eller 81 oberoende observationer.
- Vindfältets interpolering använder samma provpunkter och samma geografiska utbredning, så dess normalisering behöver inte ändras.
- Kontrollera API-svarstid, svarsstorlek och rendering på fysisk iPhone. Ingen sådan prestandaverifiering är ännu utförd.


### Buildverifiering – build #488
- GitHub Actions run `44196934911` slutfördes med resultat `success` för commit `b75f297ad15759622d04757211ef44dba7d2eb3b`.
- IPA-artefakt `Regnvakt-unsigned-IPA` (4 558 233 byte) laddades ned och ZIP-/IPA-integriteten verifierades lokalt.
- Levererad fil: `Regnvakt-unsigned-build488.ipa`.
- SHA-256: `f571a235f51a50a10909390405657944a63edee8f584fcc650e04ea5d9091090`.
- CI bekräftar kompilering och paketering; ingen fysisk iPhone-testning är gjord.


## Uppföljning efter iPhone-skärmbilder – 2026-11-18

### 7-dagarsprognos
- Skärmbilderna visar att Dagens prognos och Dagens väder har en betydligt mer genomarbetad detaljvy än den separata 7-dagarslistan.
- Varje dagskort i 7-dagarsvyn öppnar nu den återanvända `ForecastDayDetails`-vyn med samma visuella struktur som dagens prognos: temperaturhero, tvåkolumners mätkort och timlista där data finns.
- Den befintliga timserien är 48 timmar. För senare dagar visas därför tydligt att timprognos saknas i stället för att fylla ut med påhittade timvärden.
- Kortet har en tydlig tryckindikator.

### Radar / nederbördstyp
- Skärmbilden visar att användaren har valt `Typ`, och att 59 modellpunkter klassificerats som snö. Detta är Open-Meteo-prognosdata, inte RainViewer-radar.
- 46 px cirklar med mycket hög oskärpa har smält samman till en stor vit fläck. Det är en konkret visuell orsak till att typ-lagret ser fel ut.
- Cirkelradien sänktes till 19 px, opaciteten justerades till 0.30 och oskärpan till 0.78; cirkelkonturen togs bort. Avsikten är att återfå geografisk läsbarhet.
- Den faktiska RainViewer-radarbilden ligger under knappen `Regn`; `Typ` är ett separat modellbaserat prognoslager. Gränsen mellan dessa ska kommuniceras tydligt i gränssnittet.
- Fysisk verifiering efter ändring krävs. Inga påståenden om att radarn nu fungerar görs innan användaren testat och en faktisk RainViewer-bild har bekräftats.


### Buildverifiering – build #494 – 2026-11-18
- GitHub Actions run `44250503508` slutfördes med `success` för branch `feature/frost-notification-audit`, commit `b804edb5992f251f21cd7b5eea720f7171612e66`.
- IPA-artefakt `Regnvakt-unsigned-IPA` laddades ned. ZIP-arkivet och den inre IPA-filen klarade integritetstest; `Payload/Regnvakt.app/PkgInfo` finns.
- Levererad fil: `Regnvakt-unsigned-build494.ipa` (4 591 683 byte).
- SHA-256: `59ed79737ddde6050b1147172823073088678d1d6862a9404946a2ecd1ddd160`.
- CI bekräftar kompilering och paketering. Fysisk iPhone-verifiering krävs fortfarande.


### Förtydligad dagdetalj – 2026-11-18
- Dagdetaljens navigeringstitel visar nu vald veckodag i stället för att alltid säga `Dagens prognos`.
- Sektionen benämns `PROGNOS FÖR DAGEN`, så samma detaljvy fungerar tydligt för både idag och kommande dagar.
- Matchning mellan dygnsdatum och timprognos använder uttryckligen `Europe/Stockholm` i stället för enhetens aktuella tidszon. Detta undviker att timrader hamnar under fel dygn om enheten befinner sig i en annan tidszon.


## Uppföljning av 7-dagarsdetaljer och radarförväxling – 2026-11-18

### Dagdetaljer
- `ForecastDayDetails` har byggts om för att följa samma visuella struktur som `TodayWeatherDetails`: samma gradientbakgrund, platsrubrik, temperaturhero, cyan sektionsrubriker, tvåkolumners mätkort, temperaturdiagram och timlista.
- Dagsspecifika dygnsvärden används i stället för att återanvända dagens aktuella vädervärden. Därmed visas inte lufttryck, luftfuktighet eller andra mätvärden som saknas för den valda framtida dagen.
- Timserien filtreras på datum i Europe/Stockholm. Om timmar saknas visas ett tydligt meddelande i samma panelstil.

### Radarens lagerkommunikation
- Senaste skärmbilden visar att `Typ`-läget är aktivt. Detta är Open-Meteos modellbaserade nederbördstypsfält, inte RainViewer-radar.
- Knapplabeln har ändrats från `Typ` till `Prognos` och förklaringen anger nu uttryckligen att `Regn` visar RainViewer-radarn.
- RainViewer-manifestet hämtar frame paths dynamiskt och dessa används direkt i tile-URL:en. Den officiella dokumentationen anger formatet `{host}{path}/512/{z}/{x}/{y}/{color}/{options}.png` och max zoom 7. Appen använder 512 px tiles och zoomtak 7.
- En aktuell manifestkontroll visar hash-baserade frame paths. Appen använder manifestets `path` dynamiskt och är inte beroende av tidsstämpelbaserade URL:er.
- Nästa iPhone-test måste göras med knappen `Regn` aktiv. Kontrollera att RainViewer-raster syns och att platsavläsningen kan läsa tile över vald position. Om det fortfarande är tomt behövs faktisk HTTP-status från tile-förfrågan/loggning; skärmbilden med `Prognos` kan inte ensam visa om RainViewer-tile fungerar.

### Verifiering
- Ingen fysisk iPhone-verifiering av dessa senaste ändringar är ännu utförd.


## LibreWXR som primär radarkälla – 2026-11-18

### Leverantörsbyte
- LibreWXR:s publika API provas som primär källa via `https://api.librewxr.net/public/weather-maps.json`.
- API:t dokumenteras som RainViewer v2-kompatibelt. Manifestet använder samma centrala fält (`host`, `radar.past[].time`, `radar.past[].path`) och befintlig MapLibre tile-konstruktion kan därför återanvändas.
- `RadarProvider.libreWXR` har lagts till. RainViewer ligger kvar som automatisk reserv om LibreWXR:s metadata eller tile inte kan hämtas/avkodas.
- Innan LibreWXR väljs verifieras en faktisk PNG-tile vid vald plats. Ett fungerande manifest räcker inte längre som bevis för att kartan kan visa bildrutor.
- LibreWXR får zoomnivå upp till 12 enligt dokumentationen; RainViewer-reserven begränsas fortsatt till zoom 7. Platsavläsningens tilezoom följer aktiv källa.
- Kartans attribution anger LibreWXR och CC BY 4.0 när den källan används. OpenStreetMap-attribution behålls.
- Färgprofilen är fortsatt ID 2 (Universal Blue), med smoothing och snow aktiverat. LibreWXR dokumenterar ID 2 som Universal Blue.

### Datatäckning och begränsningar
- LibreWXR beskriver europeisk radarbas som OPERA (184 radarstationer i 27 länder) och ett globalt RRQPE-lager som fyller områden utanför regional radar. I sådana områden är det satellitbaserad nederbördsuppskattning, inte lokal radarobservation.
- Hudiksvall ligger inom europeiskt område, men verklig tiletäckning och bildkvalitet måste verifieras i appen.
- Den publika servern är best-effort utan garanterad upptid eller hastighet. Gratis/öppen API innebär inte SLA.
- Testmiljön i denna utvecklingssession kunde inte nå api.librewxr.net direkt (DNS ej tillgänglig). Därför är API:t implementerat med runtime-tilevalidering och RainViewer-reserv, men dess faktiska svar från iPhone är ännu inte bekräftat.
- Dokumentationskälla: https://github.com/JoshuaKimsey/LibreWXR (README, API metadata/tileformat, färgscheman och täckningsbeskrivning).

### Verifiering
- Koden är committad på `feature/frost-notification-audit`.
- CI-kompilering/paketering inväntas.
- Fysisk iPhone-verifiering återstår.


### LibreWXR – inkludera prognosrutor i tidslinjen – 2026-11-18
- Vid kodgranskning upptäcktes att manifestavkodaren endast läste `radar.past`. LibreWXR publicerar även `radar.nowcast`, men dessa framtida bildrutor visades inte i Regnvakts tidslinje.
- Manifestmodellen läser nu `nowcast` som ett valfritt fält och kombinerar observerade bildrutor med prognosbildrutor i tidsordning.
- Leverantörsvalideringen kontrollerar fortfarande den senaste observerade bildrutan, inte den senaste framtida prognosrutan. Därmed ska en ofärdig nowcast-tile inte slå ut en i övrigt fungerande radarkälla.
- Upp till 31 bildrutor behålls för tidslinjen. Detta möjliggör upp till 25 historiska + 6 framtida rutor när servern tillhandahåller dem; faktisk mängd beror på manifestet.
- Källan dokumenterar cirka två timmars historik, 10-minutersuppdatering och upp till 60 minuters nowcast. Se LibreWXR Web Integration Guide: https://librewxr.net/docs/doc-viewer?doc=web-integration-guide.


### Radargranskning efter LibreWXR-integration – 2026-11-18
- Bygg #502 slutfördes med godkänt resultat, men den körningen innehåller inte nowcast-ändringen från commit `14a3eddf`.
- Build #506 är fortfarande köad i GitHub Actions. Den innehåller LibreWXR-manifest med `radar.nowcast`.
- Vid granskning hittades kvarvarande användartext som felaktigt beskrev RainViewer som aktiv radarkälla även när LibreWXR används. Informationsrutan och felmeddelandet är nu leverantörsneutrala.
- Tidslinjens rubrik visar nu aktiv källa (LibreWXR/RAINVIEWER) i stället för ett generiskt RADAR, så det går att se vilken leverantör som faktiskt valts.
- Viktigt: manifest- och tile-validering i koden bevisar inte att MapLibre visar rasterlagret korrekt i iPhone-appen. Det kräver fortfarande en fysisk enhetstest.


### Uppföljning – leveranssäkerhet för omedelbar frostrisk och testbarhet – 2026-11-20
- Granskning av schemaläggarens livscykel visade att en aktuell frostavisering kunde tas bort vid nästa prognosuppdatering innan iOS hade levererat den. Schemaläggaren markerade dessutom aviseringen som dagens redan hanterade när den endast hade lagts i kön.
- Ändrat så att väntande omedelbara frostaviseringar bevaras över prognosuppdateringar även när en ny aktuell temperatur finns.
- Dagens dedupliceringsdatum skrivs nu när samma identifierare återfinns bland iOS levererade notiser, inte när den bara läggs i väntande kö.
- Första CI-testkörningen (#44750142014) avslöjade ett testkonfigurationsfel: testmålet kunde inte importera appmodulen `VADER` (`No such module 'VADER'`). XcodeGen-genereringen passerade.
- Flyttat `FrostRiskRules` till `VADER/FrostRiskRules.swift`. Testmålet kompilerar nu samma källfil direkt i stället för att importera appmodulen.
- Senaste kodcommit: `83cf4e1a6ae1316d37343e74c2db488bd9b6625b`. CI för denna commit inväntas.
- Fysisk iPhone-leverans är fortsatt ej verifierad.


### Fortsatt regelgranskning – tidsfönster och tysta timmar – 2026-11-20
- Flyttat `WeatherWatchRules` till den fristående filen `VADER/WeatherWatchRules.swift` så även dessa regler kan testas utan att importera appmodulen.
- Schemaläggaren använder nu den gemensamma `WeatherWatchRules.isQuietTime`-funktionen i stället för en privat kopia.
- Tysta timmar tolkas i tidszonen `Europe/Stockholm`, inklusive intervall som passerar midnatt. `none`, ogiltiga intervall och identiska start-/sluttimmar ger inget tyst intervall (fail-open).
- Lagt till tester för 8-timmars prognos-/notishorisont samt gränserna 21:59, 22:00, 06:59 och 07:00 för standardintervallet 22–07.
- Bakgrundsgranskning: appens rotvy reagerar på `scenePhase == .active` och uppdaterar då SMHI-varningar. Jag hittar ingen registrerad `BGTaskScheduler`/`BGAppRefreshTask`-hantering i den granskade appkoden. Prognosbaserade lokala notiser är därför beroende av att aktuella prognoser hämtas när appen är aktiv eller när en platsbevakning aktiveras; en kontinuerlig bakgrundshämtning är inte verifierad och ska inte utlovas.
- Senaste kodcommit: `2f9c1056cb21bf0c962ec88f6d39afea73a82204`. CI-körning inväntas.


### Slutlig korrigering av väntande frostnotis – 2026-11-20
- Verifierade att föregående ändring av notisens livscykel inte låg kvar i den aktuella grenens schedulerfil efter senare träduppdateringar. Återinfört och verifierat ändringen direkt mot aktuell branch-head.
- `preserveCurrentFrost` är nu aktiv så länge Frostvakten är på, oberoende av om en färsk temperatur finns. Befintliga väntande `.frost.current.`-requests behålls vid prognosuppdatering.
- Daglig deduplicering markeras endast när request-ID återfinns bland iOS levererade notiser. En request som bara accepterats i väntande kö räknas inte som levererad.
- Verifierad filblob: `00b6a80761b92dc70e98bca2b2801e8968992df9`.
- Senaste kodcommit: `c60b2fbcca87705fea2a5f290a645433ca64b12d`. Ny CI-körning #44751029686 är köad; resultat inväntas.


### Ytterligare skydd – återhämtning av levererad aktuell frostavisering – 2026-11-20
- Hittade ett kvarvarande gränsfall: om en omedelbar frostavisering levererats och temperaturen sedan stigit innan nästa prognosuppdatering, kunde den tidigare leveransen missas av den vanliga händelselistan. Dagens frostmarkör riskerade då att inte återställas, vilket kunde tillåta en ny prognosbaserad frostavisering samma dag.
- Schemaläggaren läser nu levererade iOS-notiser för aktuell plats och återställer frostmarkören från levererade `.frost.current.`-identifierare och deras `alertDay`, även när aktuell temperatur inte längre innebär frostrisk.
- Verifierat ändringen i aktuell gren genom att läsa tillbaka den skapade filblobben. Automatisk CI-körning #44754835740 är köad för commit `ee8f7ad54fd00cf6695a120d9eabf2ff2f669c19`.
- Tidigare CI-körningar #44750850638 och #44750635575 har passerat samtliga steg inklusive tester, iOS-byggning och paketering av osignerad IPA. De körningarna föregår den senaste korrigeringen och utgör därför inte slutligt godkännande av aktuell HEAD.
- Fysisk leverans och notisvisning på iPhone är fortfarande ej verifierade.


### Utökad tidszonstestning – 2026-11-20
- Utökat `WeatherWatchRulesTests` med gränstester för det alternativa tystnadsintervallet 23–06.
- Lagt till test av svenska övergången från vintertid till sommartid den 29 mars 2026. Testet kontrollerar att intervallet 22–07 fortfarande bedöms efter svensk lokal klocktid trots att klockan hoppar från 01:59 till 03:00.
- Senaste kodcommit: `5fc3c7f9d0cd0d65c3357e4b45ab2e60b9d7dc2f`. CI-körning inväntas.


### Granskning av parallell schemaläggning för flera platser – 2026-11-20
- Läste aktuell `WeatherNotificationScheduler` från utvecklingsgrenen och följde flödet från platsregister till iOS pending/delivered-notiser.
- Bekräftat: varje plats har egen schemaläggningstoken och egna stabila notis-ID:n. Avaktivering roterar platsens token innan väntande notiser tas bort, vilket skyddar mot att en äldre asynkron körning återlägger notiser för platsen.
- Identifierat kvarstående samordningsrisk: varje platskörning skriver samma globala `scheduledCountKey`, `scheduleUpdatedKey` och `scheduleStatusKey`. När flera platser schemaläggs parallellt kan status därför representera en mellanliggande ögonblicksbild och skrivas över av en annan platskörning. Det är inte ett tillförlitligt aggregerat slutresultat.
- Identifierat gränsfall i budgeten: `perPlaceLimit = max(1, min(8, 52 / registryCount))` ger minst en notis per plats. Om antalet registrerade platser överstiger 52 kan summan av platsbudgetarna därför överskrida den avsedda gränsen 52. Bevarade omedelbara frostnotiser ligger dessutom utanför den nya urvalslistans budgetberäkning.
- Nästa tekniska åtgärd: införa en serialiserad global samordning/kapacitetsbudget som räknar befintliga väntande Regnvakt-notiser, reserverar utrymme för SMHI och prioriterar omedelbar frost/is innan vanliga prognosnotiser. Statusvärden ska räknas och skrivas efter en samlad reconciliation, inte från varje platskörning.
- Ingen kodändring gjord i denna granskningspass. Inga tester eller byggningar kördes. Fysisk iPhone-verifiering återstår.
- CI för aktuell branch-head är inte bekräftad via commit-status eller PR-körningslistan i denna kontroll; tidigare godkända körningar gäller äldre commits och får inte räknas som verifiering av aktuell HEAD.



### Fördjupad granskning – separering av SMHI- och prognosnotiser – 2026-11-20
- Följt avstängnings- och rensningsvägarna i `WeatherNotificationScheduler`.
- Bekräftat att den globala avstängningsgrenen tar bort samtliga väntande `regnvakt.weather.`-notiser och anropar dessutom `SMHIWarningService.clearPendingNotifications()`. Det innebär att den vanliga aviseringsinställningen i denna kodväg även påverkar väntande SMHI-varningar. Detta ska inte ändras utan att inställningarnas avsedda semantik och SMHI-tjänstens egen livscykel har verifierats.
- Bekräftat att `removeAll()` rensar både `regnvakt.weather.` och `smhi.` från väntande och levererade notiser. Denna metod är en bred totalrensning och får inte återanvändas som en vanlig plats- eller prognosreconciliation.
- Bekräftat att per-plats schemaläggning endast filtrerar och ersätter sina egna `regnvakt.weather.<plats>.`-identifierare. SMHI-notiser räknas inte in i den nuvarande 52-gränsen; kommentaren om reserverat utrymme är därför inte en faktisk kapacitetsreservation.
- Arkitekturkrav för nästa implementation: behåll tydliga ägarskapsgränser mellan prognosnotiser och SMHI-varningar. Reconciliation ska endast ta bort identifierare som Regnvakt-schemaläggaren äger, räkna verkligt kvarvarande pending-notiser innan kapacitet väljs och aldrig radera SMHI-varningar som bieffekt av en vanlig prognosuppdatering.
- Ytterligare verifiering krävs av SMHI-tjänstens egna inställningar och identifierarformat innan ändring av avstängningsbeteendet. Ingen kodändring gjord i denna granskning.
- Tester/build kördes inte i denna dokumentationspass. Branchens aktuella CI-resultat är fortsatt inte bekräftat; fysisk iPhone-verifiering återstår.



### Kapacitetsmodell och SMHI-kö – fördjupad verifiering – 2026-11-20
- Återkontrollerade aktuell branch-head: `feature/frost-notification-audit` är identisk med dokumenterad commit `d0377eb86805a29b319f21c722b8b45cfdd96d05`. Draft PR #1 är fortsatt öppen. Inga workflow-körningar returnerades för denna commit; aktuell kod är därför inte CI-verifierad.
- Lokaliserade SMHI-implementationen till `VADER/NotificationInboxView.swift` och följde dess faktiska köhantering, inte bara anropsställena i inställningsvyn.
- Bekräftat att SMHI har en egen actor (`SMHIWarningNotificationGate`) för deduplicering och samtidiga anspråk. SMHI-tjänsten räknar befintliga väntande `smhi.`-requests och tillåter högst åtta aktiva SMHI-requests i sin egen kö. Varningar prioriteras röd, orange, gul.
- Bekräftat att SMHI:s kö och prognosschemaläggarens urval är två separata budgetar. Prognosschemaläggaren väljer upp till 52 notiser i teorin, medan SMHI separat kan lägga till upp till åtta. Prognosbudgeten läser inte in övriga väntande appnotiser som en faktisk global kapacitetsbudget.
- Förtydligat att enbart ändra `perPlaceLimit` inte löser problemet: platskörningarna skapar, tar bort och ersätter requests asynkront och skriver globala statusfält oberoende av varandra. En korrekt lösning behöver samla kandidater från samtliga registrerade platser, ta hänsyn till redan väntande requests och bevarade omedelbara frostnotiser, göra ett enda globalt urval och skriva status först efter avslutad reconciliation.
- Säkerhetskrav: omedelbar frost och halkrisk ska ha högsta prioritet; SMHI:s befintliga kö och varningsägarskap ska bevaras; prognosreconciliation får endast ersätta `regnvakt.weather.`-identifierare. Huvudreglagets avsiktliga avstängning av båda kanalerna ska fortsatt hanteras explicit, inte som sidoeffekt av vanlig prognosuppdatering.
- Ingen kodändring gjord: befintlig arkitektur behöver först omformas till en global reconciliation för att undvika att en isolerad budgethjälpare ger falsk trygghet. Inga tester eller byggen kördes. iPhone-verifiering återstår.
- Nästa implementation: extrahera en ren, testbar urvalsmodell och koppla den till en enda samlad schemaläggningsoperation. Tester ska omfatta 1, 8, 52 och fler än 52 bevakade platser, kvarvarande frostrequests, SMHI-reserv, redan väntande notiser, noll tillgängliga platser och samtidig uppdatering/avaktivering.


### Första implementationen av global notisbudget – 2026-11-20
- Branch-head vid arbetets start var `a9295161ec3a509ce9f7c75e0d1ffaf0146b6ca9`; draft PR #1 var öppen mot `feature/wind-radar`.
- Tillagt `VADER/WeatherNotificationBudget.swift`: Foundation-baserad och deterministisk urvalsmodell med prioritetsklasserna omedelbar frost, säkerhetskritisk frost/is och vanlig prognos.
- Urvalsmodellen deduplicerar stabila identifierare, sorterar deterministiskt, filtrerar redan levererade identifierare och räknar bevarade väntande omedelbara frostnotiser före övriga kandidater. Redan väntande frostnotiser behålls även om de ensamma överskrider inmatad kapacitet; säkerhetsnotiser tas inte bort för att passa ett budgettal.
- Tillagt `Tests/WeatherNotificationBudgetTests.swift` med tester för kapacitetsgränserna 0, 1, 8 och 52 (80 kandidater från 57 plats-ID:n), global prioritetsordning över flera platser, bevarad frost, leveransdeduplicering, dubbla identifierare och deterministisk sortering.
- Uppdaterat `project.yml` så att produktionskällan även kompileras direkt i testmålet, i linje med tidigare lösning för fristående regeltester.
- Uppdaterat `docs/NOTIFICATION_RECONCILIATION_DESIGN.md` med implementeringsstatus och tydlig avgränsning.
- Verifiering: samtliga fyra ändrade/nya filer återlästa från GitHub. Produktionskällan för urvalsmodellen har klarat `swiftc -typecheck` med Swift 6.2.1 på Linux. Detta är endast syntax-/typkontroll av den fristående filen, inte XCTest, XcodeGen, iOS-bygg eller integrationstest.
- CI: inga PR-workflow-körningar returnerades för aktuell HEAD `07b66ff07676e32d69f665123e8698d11b6415c4`. Ingen Xcode-miljö finns lokalt. Tester och iOS-build är därför inte verifierade.
- Viktig begränsning: urvalsmodellen är ännu inte inkopplad i `WeatherNotificationScheduler`. Den globala reconciliationen, kapacitetsberäkningen mot verkliga pending SMHI/övriga requests, samtidighetsskyddet och samlad statusuppdatering återstår. Funktionen får inte betraktas som färdig.
- Branch/commit: `feature/frost-notification-audit`, aktuell HEAD `07b66ff07676e32d69f665123e8698d11b6415c4`. Draft PR #1 är fortsatt öppen och har inte slagits ihop.
- Fysisk iPhone-verifiering och IPA är inte aktuella förrän global scheduler-integration och CI har passerat.


## SMHI-ägarskap vid avstängning av prognosnotiser – 2026-11-20

### Ändring
- `VADER/WeatherNotificationScheduler.swift`: den globala avstängningsgrenen för prognosschemaläggaren tar inte längre bort `smhi.*`-notiser.
- Prognosschemaläggaren äger endast `regnvakt.weather.*`. SMHI:s notisägare ansvarar för `smhi.*`.
- Huvudreglaget i `NotificationSettingsView` har redan en uttrycklig avstängningshantering som anropar `SMHIWarningService.clearPendingNotifications()`. Därmed ligger den avsiktliga användaråtgärden kvar hos inställningsflödet i stället för att en vanlig prognosuppdatering kan radera SMHI-notiser.

### Verifiering
- Källan och inställningsflödet granskades på `feature/frost-notification-audit`.
- Bekräftat i koden: huvudreglagets `onChange` städar SMHI-notiser när användaren stänger av alla aviseringar; den vanliga prognosschemaläggaren behöver därför inte göra samma sak.
- Ingen iOS-build eller XCTest körd i denna miljö. Ingen fysisk enhetstestning utförd.

### Filer
- `VADER/WeatherNotificationScheduler.swift`
- `docs/DEVELOPMENT_LOG.md`

### Kvarstår
- Den globala schemaläggaren är fortfarande inte integrerad. Per-plats-jobben och delade statusnycklarna kvarstår och måste ersättas av en enda global reconciliation innan budgetfunktionen kan betraktas som färdig.


## Förberedande kapacitetsberäkning för global notisbudget – 2026-11-20

### Ändringar
- `VADER/WeatherNotificationBudget.swift`: tillagt `availableForecastCapacity` som räknar tillgängligt utrymme efter total appbudget, reserverad marginal, väntande SMHI-notiser och väntande notiser i andra namespace.
- `Tests/WeatherNotificationBudgetTests.swift`: tre tester tillagda för avräkning av externa notiser, nollgolv och negativa indata.
- `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`: beskriver formeln och markerar att den ännu inte används av produktionsschemaläggaren.

### Verifiering
- Ändrade käll- och testfiler återlästa från GitHub efter uppdatering.
- Ingen XCTest, XcodeGen eller iOS-build körd. Ingen CI-körning bekräftad.
- Funktionen är fristående och inte inkopplad i `WeatherNotificationScheduler`; detta är förberedande logik, inte färdig global budgetering.

### Filer
- `VADER/WeatherNotificationBudget.swift`
- `Tests/WeatherNotificationBudgetTests.swift`
- `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`
- `docs/DEVELOPMENT_LOG.md`

### Kvarstår
- Fastställ appens konservativa budget/reserv som produktpolicy, utan att kalla den iOS-plattformsgräns.
- Implementera en enda global reconciliation och koppla in både kapacitetsberäkningen och urvalsmodellen.
- Lägg till integrationstester för verkliga pending requests, samtidighet, borttagning av platser och aggregerad status.


### Fördjupad spårning av anropsflödet för global reconciliation – 2026-11-20

#### GitHub-status vid arbetets start
- PR #1 är öppen, draft och inte sammanslagen. Aktuell head är `83fb73a3a96dbc346b5ecd534b61127b2fb19038`.
- GitHub rapporterar nu `mergeable: true`; den tidigare observationen `mergeable: false` är inte längre aktuell.
- Jämförelsen mot `feature/wind-radar` visar 428 commits före och 0 bakom. Inga PR-workflow-körningar returnerades för den kontrollerade committen. Detta bekräftar inte att CI har passerat.

#### Verifierade anropsvägar
- `WeatherViewModel.init()` anropar `refreshFromStoredForecast()` vid start.
- `NotificationSettingsView` anropar `refreshFromStoredForecast()` vid ändringar av huvudreglage, vädervaktsreglage, förvarningstid och tysta timmar.
- `WeatherViewModel.setMonitoring(enabled: true)` hämtar en prognos, anropar `refresh(...)` och därefter `refreshFromStoredForecast()`. Det ger både ett direkt platsjobb och en ny omgång platsjobb från registret.
- `WeatherViewModel.setMonitoring(enabled: false)` tar bort platsens requests och registerpost, och anropar därefter `refreshFromStoredForecast()`.
- `WeatherViewModel.removePlace()` använder samma borttagnings- och omplaneringsflöde.
- `WeatherViewModel.loadWeather()` anropar `refresh(...)` för den valda platsen om den bevakas och hämtar sedan prognoser för övriga bevakade platser med separata `refresh(...)`-anrop.
- Varje `refresh(...)` startar omedelbart ett eget asynkront `schedule(...)`-jobb. `refreshFromStoredForecast()` skapar dessutom ett separat jobb per registrerad plats. Det bekräftar att samtidighetsproblemet inte bara gäller statusnycklarna utan även att samma plats kan få överlappande schemaläggningsjobb.

#### Konsekvenser som måste hanteras i implementationen
- `refresh(...)` måste bli en registeruppdatering följd av en enda global reconciliation, inte starta ett eget platsjobb.
- `refreshFromStoredForecast()` måste ta en enda snapshot av hela registret och starta exakt en reconciliation.
- Borttagning måste invalidiera pågående reconciliation och starta en ny global reconciliation efter att registerändringen är synlig. En platsvis asynkron rensning får inte kunna lämna kvar ett gammalt urval eller skriva status efter den nya körningen.
- Den nuvarande `schedule(...)`-metoden blandar händelsegenerering, iOS-requestkonstruktion, behörighetskontroll, per-plats urval, rensning, add och global statusrapportering. Dessa ansvar måste delas innan en global commit kan göras säkert.
- Nuvarande urval bevarar väntande aktuell frost per plats, men budgeten väljs före pending-snapshot och räknar inte SMHI eller övriga namespace. En global implementation måste bygga bevarade kandidater från den faktiska pending-snapshoten och därefter välja alla platser gemensamt.
- Den nuvarande metoden skriver global status även från felhantering inne i varje platsjobb. Fel måste i stället samlas och rapporteras från den globala reconciliationens slutresultat.

#### Verifiering och avgränsning
- Granskat aktuell scheduler, budgetmodell, budgettester, NotificationSettingsView och WeatherService på utvecklingsgrenen.
- Ingen källkod ändrades i denna granskning. Inga XCTest, XcodeGen, iOS-build eller enhetstester kördes.
- Nästa kodsteg är att extrahera requestbyggandet från den gamla platsvisa `schedule(...)`-metoden och införa en enda global reconciliation med generationskontroll före borttagning och varje tillägg.
- Ingen IPA har byggts. Fysisk iPhone-verifiering återstår.


### Klassificering av väntande notiser per namespace – 2026-11-20

- Lade till `WeatherNotificationPendingCounts` och `WeatherNotificationBudget.countExternalPendingRequests(...)`.
- Klassificeringen räknar `smhi.*` separat, räknar alla andra externa namespace som unrelated och exkluderar `regnvakt.weather.*`, eftersom forecast-namespace ska ersättas av reconciliation.
- Lade till två XCTest-fall för blandade namespace samt tomma/okända namespace.
- `WeatherNotificationBudget.swift` och `WeatherNotificationBudgetTests.swift` ändrades. Ändringen är en testbar byggsten och är ännu inte inkopplad i live-schemaläggaren.
- Lokal kontroll: `swiftc -typecheck` av den isolerade Foundation-baserade budgetkällan passerade. XCTest/XcodeGen/iOS-build kan inte köras i denna Linux-miljö.
- Commit: `cfdc03e0ee798f12931870a0c7e30664c09a2de1` (budgetmodell), följt av `c69925f168d63bec9daabe91c9f979ed18c46ee9` (tester).
- Kvar: koppla klassificeringen till en enda pending-snapshot i global reconciliation och verifiera med integrationstester. Ingen IPA eller fysisk enhetstestning.


### Kantfallstestning av global notisbudget – 2026-11-20
- GitHub kontrollerades före arbetet: `feature/frost-notification-audit` låg på `1166a073790ee6a45722f20b475ec7676abff1dc`; PR #1 var öppen, draft och `mergeable: true`. Commit-status var `pending` utan statuskontroller och inga PR-workflow-körningar returnerades.
- Utökade `Tests/WeatherNotificationBudgetTests.swift` med två fall: samtliga redan väntande aktuella frostnotiser bevaras även när de tillsammans överstiger kapaciteten, och tomma identifierare ignoreras när kapaciteten är negativ.
- Uppdaterade `docs/NOTIFICATION_RECONCILIATION_DESIGN.md` så att status och verifieringsgränser speglar testtillägget.
- Verifiering: en fristående Swift-exekvering av budgetmodellens relevanta logik passerade fem kontroller: namespace-klassificering, avräkning av externa notiser, global säkerhetsprioritet, bevarad frost vid noll kapacitet och deduplicering av levererade ID:n. Detta var en separat harness, inte XCTest och inte full verifiering av repositoryts testmål.
- Inga iOS-ramverk, XcodeGen, iOS-build eller fysisk iPhone kunde verifieras i Linux-miljön. Ingen IPA byggd.
- Filer: `Tests/WeatherNotificationBudgetTests.swift`, `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`, `docs/DEVELOPMENT_LOG.md`.
- Kodens globala reconciliation är fortfarande inte integrerad. Per-plats `schedule(...)`-jobb, separata pending-snapshots och delade statusuppdateringar kvarstår. Nästa steg är att extrahera requestgenereringen och koppla kandidaterna till en enda generationsskyddad reconciliation.


### Fastställd kapacitetspolicy inför global scheduler – 2026-11-20

- GitHub kontrollerades före ändring: PR #1 är fortsatt öppen, draft och osammanslagen. Grenen `feature/frost-notification-audit` låg på `f5647bbfaab27551f16401eaaa5d21108d99e4df`; PR rapporterade `mergeable: true`.
- Fastställde en första konservativ Regnvakt-policy: total pending-budget 52 och extra reserverat utrymme 8. Detta är appens interna budget, inte en iOS-plattformsgräns. Faktiskt väntande SMHI- och övriga notiser ska dras av utöver reserven.
- `VADER/WeatherNotificationBudget.swift`: lade till namngivna konstanter för totalbudget och reserv.
- `Tests/WeatherNotificationBudgetTests.swift`: kapacitetstester använder nu konstanterna och ett uttryckligt policytest verifierar grundkapaciteten 44.
- `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`: dokumenterade beslutet och dess avgränsning.
- Verifiering: ändringarna sparades sekventiellt via GitHub och ska återläsas i slutkontrollen. XCTest och iOS-build är inte körda i denna miljö. Ingen CI-körning har ännu verifierats för den nya HEAD.
- Kvar: implementera den enda generationsskyddade globala reconciliationen och koppla in budget, pending-klassificering och urval. Inga IPA- eller iPhone-tester är genomförda.


### Interimistiskt skydd mot notisbudgetens platsöverskridande – 2026-11-20

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och inte sammanslagen; utvecklingsgrenen var `feature/frost-notification-audit`.
- `VADER/WeatherNotificationBudget.swift`: lade till `interimPerPlaceLimit(registryCount:)`, som fördelar grundkapaciteten 44 (total appbudget 52 minus reserv 8) mellan registrerade platser och aldrig tvingar fram minst en notis per plats.
- `VADER/WeatherNotificationScheduler.swift`: den gamla beräkningen `max(1, min(8, 52 / registryCount))` ersattes med den nya tillfälliga hjälpfunktionen. Därmed kan fler än 44 platser inte automatiskt ge minst en ny prognosnotis var.
- `Tests/WeatherNotificationBudgetTests.swift`: test tillagt för 1, 8, 44, 45, 52 och 0 registrerade platser.
- `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`: begränsningarna för interimslösningen dokumenterade.
- Verifiering: GitHub-uppdateringarna lyckades; slutlig återläsning och branch/PR-kontroll följer. XCTest, Xcode/iOS-build och fysisk enhetstestning är inte körda i denna miljö.
- Begränsning: detta är inte global reconciliation. Kapaciteten tar inte hänsyn till live-pending SMHI/övriga requests, kandidater väljs fortfarande per plats och parallella statusuppdateringar kvarstår.
- Kvar: implementera en enda global read/select/replace/add/status-cykel med generationsskydd. Ingen IPA byggd.

### Skydd mot föråldrade schemaläggningsfel – 2026-11-20

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och osammanslagen. Grenen feature/frost-notification-audit pekade på df6d6d8c3a02cc4e5f4afba79dc207ca2e2c688c; PR var mergeable vid kontrollen.
- VADER/WeatherNotificationScheduler.swift: felhanteringen efter UNUserNotificationCenter.add kontrollerar nu platsens token och globala token innan den skriver ett schemaläggningsfel till delad status.
- Syfte: ett äldre asynkront platsjobb som misslyckas efter att ha blivit ogiltigförklarat ska inte kunna skriva över status från en nyare uppdatering.
- Verifiering: ändringen är avgränsad till felgrenen och bygger på befintliga tokenkontroller i samma metod. Filen ska återläsas och diffen granskas efter commit. XCTest/iOS-build kan inte köras i denna Linux-miljö.
- Filer: VADER/WeatherNotificationScheduler.swift, docs/DEVELOPMENT_LOG.md.
- Kvar: detta löser endast en sen status-skrivning; flera platsjobb och separata statusuppdateringar finns fortfarande. Nästa större steg är requestgenerering som gemensam kandidatlista och en enda global reconciliation.

### Extraherad prognosbaserad notisgenerering – 2026-11-21

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och osammanslagen; grenen feature/frost-notification-audit låg på fe9ca77fb32945743e46060971193e891580a051 och PR rapporterade mergeable true.
- VADER/WeatherNotificationScheduler.swift: flyttade omvandlingen från prognoshändelser till UNNotificationRequest till den separata funktionen makeRequests(place:hours:currentTemperature:defaults:locationID:). Den befintliga schemaläggaren anropar nu funktionen och behåller därefter sin nuvarande sortering, urvalsgräns och platsvisa ersättning.
- Syfte: separera renare prognos-/notisgenerering från själva schemaläggningscykeln, så att nästa steg kan samla requests från flera platser i en gemensam kandidatlista utan att duplicera innehålls- och identifierarlogiken.
- Bevarade befintliga regler för svensk tidszon, tystnadstider, frost/halkprioritet, stabila identifierare och innehåll. Ingen ändring av budget- eller urvalspolicy i denna del.
- Verifiering: filen återlästes efter ändringen; kontroll visade att makeRequests returnerar request-listan och att anropsstället använder var eftersom den befintliga sorteringen muterar listan. XCTest, Xcode/iOS-build och fysisk enhetstestning är inte körda.
- Filer: VADER/WeatherNotificationScheduler.swift, docs/DEVELOPMENT_LOG.md.
- Kvar: schedule(...) är fortfarande platsvis, använder interimistisk per-platsgräns och skriver delad status per jobb. Nästa steg är att extrahera en kandidatmetadatafunktion och därefter införa en enda generationsskyddad global reconciliation.

### Kandidatmetadata inkopplad i befintligt notisurval – 2026-11-21

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och osammanslagen; feature/frost-notification-audit låg på ae05f52b2af5428a67646c758de1868cad4c8dd2 och PR rapporterade mergeable true.
- VADER/WeatherNotificationBudget.swift: lade till makeCandidate(...) för gemensam och testbar mappning av notiser till immediateFrost, safetyCritical eller forecast samt flagga för redan väntande aktuell frost.
- Tests/WeatherNotificationBudgetTests.swift: lade till tester för prioritetsmappning och bevarandeflagga.
- VADER/WeatherNotificationScheduler.swift: lade till makeCandidates(...) som mappar UNNotificationRequest till kandidatmetadata. Den platsvisa schedule(...) läser nu pending/delivered innan urval och använder WeatherNotificationBudget.select(...) i stället för egen sortering/prefix-selektion. Urvalet bevarar deterministisk ordning från select.
- docs/NOTIFICATION_RECONCILIATION_DESIGN.md: dokumenterade inkopplingen och avgränsningen.
- Verifiering: samtliga ändrade filer återlästes efter GitHub-uppdatering. Inga XCTest-, XcodeGen- eller iOS-build-resultat finns; GitHub workflow-körning för HEAD har ännu inte verifierats. Ingen fysisk enhet eller IPA.
- Filer: VADER/WeatherNotificationBudget.swift, Tests/WeatherNotificationBudgetTests.swift, VADER/WeatherNotificationScheduler.swift, docs/NOTIFICATION_RECONCILIATION_DESIGN.md, docs/DEVELOPMENT_LOG.md.
- Kvar: urvalet är fortfarande per plats med interimistisk kapacitet. Global pending-snapshot, globalt urval, en enda destructive replace/add-cykel, generationsskydd och en enda aggregerad statusuppdatering är inte implementerade.


### Kapacitet från gemensam pending-snapshot – 2026-11-21

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och osammanslagen; feature/frost-notification-audit låg på 305cef57c4a54b4117879c15da47f2061acbd36e och PR rapporterade mergeable true.
- VADER/WeatherNotificationBudget.swift: lade till availableForecastCapacity(pendingIdentifiers:), som klassificerar en pending-snapshot och beräknar prognosutrymmet med appens budget 52, reserverat utrymme 8 samt avräkning för väntande SMHI- och övriga notiser. Regnvakts egna forecast-ID:n räknas inte av eftersom reconciliation ska ersätta dem.
- Tests/WeatherNotificationBudgetTests.swift: lade till tester för blandade namespaces och för att kapaciteten aldrig blir negativ när externa notiser fyller budgeten.
- Verifiering: ändringarna skrevs till GitHub. XCTest och iOS-build är inte körda i denna miljö; återläsning och slutlig branch-/PR-kontroll ska genomföras.
- Filer: VADER/WeatherNotificationBudget.swift, Tests/WeatherNotificationBudgetTests.swift, docs/NOTIFICATION_RECONCILIATION_DESIGN.md, docs/DEVELOPMENT_LOG.md.
- Kvar: helpern är ännu inte inkopplad i live-schemaläggaren. Nästa steg är den globala reconciliationen som använder en enda pending-/delivered-snapshot för samtliga platser.


### Korrigerat förväntat kapacitetsvärde i test – 2026-11-21

- Vid eftergranskning av det nya testet för blandade pending-namespace upptäcktes ett fel i testets förväntade värde: 52 totalbudget − 8 reserverade − 2 SMHI − 2 övriga = 40, inte 34.
- Tests/WeatherNotificationBudgetTests.swift: korrigerade förväntat värde till 40. Produktionslogiken ändrades inte.
- Verifiering: aritmetiken kontrollerad manuellt och ändringen sparad i GitHub. XCTest är inte körda.
- Filer: Tests/WeatherNotificationBudgetTests.swift, docs/DEVELOPMENT_LOG.md.
- Kvar: global reconciliation är fortfarande inte inkopplad i live-schemaläggaren.


### Serialiserad prognosuppdatering med global generationsspärr – 2026-11-21

- GitHub kontrollerades före arbetet: PR #1 var öppen, draft och osammanslagen; feature/frost-notification-audit låg på a1e0079cd42db79aeca288efeb807189f02fec28 och PR rapporterade mergeable true.
- VADER/WeatherNotificationScheduler.swift: refresh(place:...) uppdaterar nu registret och startar en gemensam refreshFromStoredForecast()-batch i stället för ett separat schedule-task för den enskilda platsen.
- refreshFromStoredForecast() roterar nu globalScheduleTokenKey vid varje ny batch, skapar platsvisa token för ett sorterat register-snapshot och schemalägger platserna sekventiellt i en enda Task. Äldre batcher stoppas när deras globala token inte längre gäller. Stale forecasts äldre än två timmar hanteras fortsatt utan att armera nya prognosnotiser.
- Samma metods legacy-grenar kontrollerar nu global token efter asynkron pending-läsning eller före schemaläggning. Detta skyddar även migreringsvägen mot att en gammal batch skriver status eller startar ett föråldrat jobb.
- Kodgranskning hittade även en felaktigt dubblerad backslash i ett Swift key path-uttryck för pending identifiers; den är korrigerad till `\.identifier`.
- Verifiering: ändrad fil återlästes och kontrollerades för sekventiell loop, global generationskontroll, frånvaro av direkt schedule-task i refresh(place:) samt korrekta key paths. XCTest, Swift/iOS-build och fysisk enhetstestning är inte körda.
- Filer: VADER/WeatherNotificationScheduler.swift, docs/DEVELOPMENT_LOG.md, docs/NOTIFICATION_RECONCILIATION_DESIGN.md.
- Viktig begränsning: detta är en serialiserad övergångslösning, inte den färdiga globala urvalsalgoritmen. Varje plats använder fortfarande interimistisk kapacitet och läser notification-center snapshots separat. Ett enda globalt kandidatval och en enda replace/add/status-cykel återstår.


### Användarrapporterat fel: aviseringar utlöses vid appstart – 2026-11-21

**Rapport:** Användaren får en ny notisbanner ovanpå appen direkt när Regnvakt öppnas. Det gäller både vanliga väderaviseringar och SMHI-aviseringar; SMHI-innehållet upplevs ofta som gammalt. Användaren upplever dessutom att SMHI-aviseringar inte kommer när appen är stängd.

**Källkodsspårning på `feature/frost-notification-audit` (HEAD före denna dokumentationsändring: `4e3f84fc273014dc9320533d59bf0196b388a873`):**

- `VADER/ContentView.swift`: `scenePhase == .active` anropar `weatherModel.refreshSMHIWarnings()`. Detta sker när appen går till aktivt läge.
- `VADER/WeatherService.swift`: `refreshSMHIWarnings()` startar `SMHIWarningService.checkAndNotify(at:)`. Samma kontroll startas även från `loadWeather(...)`.
- `VADER/NotificationInboxView.swift`: varje aktiv SMHI-varning som inte redan är deduplicerad skapas som en lokal notis med `UNTimeIntervalNotificationTrigger(timeInterval: 2)`. Det innebär att en kontroll som startar vid appöppning kan skapa en banner ungefär två sekunder senare. Det är en konkret kodväg som matchar användarens observation.
- `VADER/WeatherService.swift`: `WeatherViewModel.init()` kör `WeatherNotificationScheduler.refreshFromStoredForecast()` vid appstart.
- `VADER/WeatherNotificationScheduler.swift`: sparad aktuell temperatur kan generera en omedelbar frostrisknotis med två sekunders trigger om prognosposten är högst två timmar gammal och dagens frostdeduplicering inte redan är satt. Detta är en andra konkret kodväg för en notis vid appstart.
- SMHI-kontrollen filtrerar bort varningar vars sluttid har passerat och skiljer aktiva från kommande varningar. En gammal banner kan därför bero på att varningen fortfarande är aktiv enligt SMHI, eller på att en tidigare lokal begäran redan hunnit köas; detta måste verifieras mot faktisk pending-/delivered-status på enheten.
- SMHI:s signatur-gate försöker deduplicera accepterade notiser, men källkodsläsning ensam bevisar inte varför användaren ändå ser upprepning. Behöver testa persisted signatures, epoch och pending identifiers på enheten.

**Bedömning:** Det är verifierat i källkoden att appaktivering kan starta en SMHI-kontroll som lägger en tvåsekundersnotis, och att appstart kan återställa en omedelbar frostnotis från sparad prognos. Det är ännu inte verifierat att dessa två vägar ensamma förklarar samtliga banners. Att SMHI-notiser uteblir när appen är stängd behöver separat undersökning av iOS leverans/foreground-presentation och hur ofta SMHI-data faktiskt kontrolleras när appen inte är aktiv. Nuvarande kod visar en kontroll vid appaktivering och väderladdning; någon verifierad serverbaserad pushkanal finns inte i denna implementation.

**Ändringar i denna arbetsinsats:** Endast dokumentation av rapport och källkodsspårning. Ingen produktionslogik ändrad. Ingen notisrensning eller beteendeförändring införs innan pending/delivered-ägarskap och förväntat beteende har verifierats.

**Filer granskade:** `VADER/ContentView.swift`, `VADER/WeatherService.swift`, `VADER/NotificationInboxView.swift`, `VADER/WeatherNotificationScheduler.swift`.

**Verifiering:** GitHub-källkod återläst på PR #1:s head. Ingen iOS-build, XCTest eller fysisk enhetstestning utförd. PR #1 är öppen, draft och omerslagen; inga workflow runs hittades för aktuell head vid kontrollen.

**Nästa steg:**
1. Spåra `UNUserNotificationCenterDelegate`-registrering och `willPresent`-hantering för att fastställa foreground-presentation.
2. Kontrollera samtliga anropsvägar för `refreshSMHIWarnings()` och eventuell bakgrundsuppgift.
3. Lägg till diagnostik/testbar ren logik för att inte schemalägga en ny omedelbar SMHI-notis enbart för att appen aktiveras; notifiering ska styras av ny/ändrad varning och korrekt giltighet, inte av att vyn öppnas.
4. Granska aktuell-frostens appstartsbeteende så att en gammal sparad temperatur inte orsakar en oönskad omedelbar banner.
5. Verifiera på iPhone med appen i förgrund, bakgrund och helt avslutad innan felet markeras löst.


### Förgrundspresentation – ytterligare rotorsak identifierad – 2026-11-21

Fortsatt granskning hittade appens notisdelegat i `VADER/VADERApp.swift`:

```swift
completionHandler([.banner, .sound, .list])
```

`RegnvaktNotificationDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:)` begär alltså banner, ljud och notiscenterlista för **varje** notis som levereras medan appen är i förgrunden. Detta förklarar varför en redan köad eller nyss utlöst notis kan visas ovanpå appen när användaren öppnar den. Det är en separat mekanism från att scheduler/SMHI skapar själva notisbegäran.

**Verifierad kedja:**
- `VADER/VADERApp.swift`: alla förgrundsnotiser presenteras med banner och ljud.
- `VADER/ContentView.swift`: appaktivering startar SMHI-kontroll.
- `VADER/NotificationInboxView.swift`: nya aktiva SMHI-varningar kan schemaläggas med två sekunders fördröjning.
- `VADER/WeatherService.swift`: appstart startar även återställning av prognosnotiser.
- `VADER/WeatherNotificationScheduler.swift`: aktuell frost kan schemaläggas om sparad prognos/temperatur fortfarande är färsk.

**Designbeslut som krävs före ändring:** Ska appen visa banner/ljud när en notis levereras medan Regnvakt redan är öppen, eller ska den bara uppdatera notisinkorgen/olästmarkeringen och låta iOS visa notisen när appen ligger i bakgrunden? Nuvarande kod väljer alltid banner + ljud + lista. Att tysta alla förgrundsnotiser kan även dölja en genuint ny säkerhetsvarning medan användaren tittar på appen. Ingen ändring görs utan att definiera detta beteende.

**Bakgrundsbegränsning:** `VADERApp.swift` importerar `BackgroundTasks`, men den granskade app-entry-filen registrerar ingen BGTask. Källkodsspårningen har ännu inte visat någon verifierad återkommande bakgrundsuppgift som hämtar SMHI-data när appen är avslutad. Lokala notiser kan levereras när de redan är schemalagda, men kan inte på egen hand upptäcka en senare publicerad varning utan att appen körs eller extern push används.

**Status:** Rotorsak för att förgrundsnotiser visas som banners är verifierad i källkoden. Orsaken till upprepade/gamla SMHI-notiser är delvis spårad men behöver pending/delivered-diagnostik på enheten. Ingen produktionskod ändrad.


### SMHI-notisernas giltighet och appaktiveringsflöde – fördjupad granskning 2026-11-21

- Återläst hela SMHI-flödet i `VADER/NotificationInboxView.swift`, inklusive `SMHIWarningNotificationGate`, `checkAndNotify(at:)`, identifierargenerering och pending-rensning.
- Bekräftat att SMHI-signaturen består av varningsområdets ID, nivå, rubrik och starttid. Gate sparar accepterade signaturer i UserDefaults och återanvänder dem endast när de fortfarande finns i den aktuella aktiva mängden. En redan pending request med samma deterministiska ID återhämtas som accepterad i gaten i stället för att läggas till igen.
- Bekräftat att pending SMHI-requests som inte längre finns i mängden aktiva varningar för de bevakade koordinaterna tas bort vid nästa lyckade SMHI-kontroll. Den kontrollen läser pending-kön och skyddar rensningen med notification epoch.
- Identifierad begränsning: den skapade SMHI-notisens `userInfo` innehåller endast `watch`, `warningID` och `area`; själva notisen saknar start-/sluttid och explicit giltighetstid. Triggern är två sekunder. Giltighetskontrollen sker alltså före schemaläggning och vid nästa lyckade kontroll/rensning, inte som en separat expiration-policy på den redan skapade notisen.
- Den här konstruktionen gör inte en gammal varning automatiskt felaktig: en varning som SMHI fortfarande anger som aktiv och som påverkar en bevakad koordinat kan vara legitim att visa. För att avgöra användarens upplevda gamla varning krävs därför jämförelse mellan notisens warningID/area, SMHI:s aktuella start/slut och enhetens pending-/delivered-lista.
- Ingen kodändring genomförd i denna omgång. Vi ska inte ändra deduplicering eller rensa pending-notiser utan att först fånga faktisk köstatus; det riskerar att förlora giltiga säkerhetsvarningar.
- Nästa tekniska steg: skapa en ren, testbar notifieringspolicy som skiljer (1) kontroll/uppdatering av varningsdata, (2) ny eller ändrad aktiv varning, (3) tillägg av lokal notis och (4) förgrundspresentation. Appaktivering ska inte ensam vara skäl att återavisera en oförändrad aktiv varning.
- Verifiering: GitHub-källkod återläst på utvecklingsgrenen. Inga XCTest-, Xcode-/iOS-build- eller fysiska enhetstester har körts. Ingen IPA byggd.


### Första-baseline för SMHI-varningar – 2026-11-21

- VADER/NotificationInboxView.swift: infört en separat baseline för aktiva SMHI-signaturer. Vid första lyckade kontrollen efter installation/uppgradering sparas de varningar som redan är aktiva utan att skapa nya lokala notiser. De visas fortfarande i varningsflödet.
- Vid senare lyckade kontroller jämförs aktuell signaturmängd med föregående snapshot. Endast nytillkomna eller ändrade aktiva signaturer går vidare till notisschemaläggningen. Att appen aktiveras är därmed inte ensamt skäl att spela upp en tidigare aktiv varning.
- Baseline uppdateras bara efter att SMHI-data hämtats och notisbehörigheten är tillgänglig. Om schemaläggningen misslyckas eller notiser stängs av under den asynkrona operationen släpps signaturen ur baselinen, så nästa kontroll kan försöka igen.
- VADER/SMHIWarningNotificationPolicy.swift: tillagd Foundation-baserad, ren urvalsregel för nytillkomna signaturer.
- Tests/SMHIWarningNotificationPolicyTests.swift: fyra XCTest-fall för första baseline, ny/ändrad varning, återkomst efter att en varning försvunnit samt oförändrad varning.
- project.yml: den rena policyfilen inkluderad i VADERTests-källorna.
- Säkerhetsavgränsning: befintliga pending-notiser rensas inte blint. En redan köad giltig SMHI-varning kan därför fortfarande levereras; stale pending-requests tas bort enligt befintlig kontroll mot aktuell aktiv mängd. Förgrundspresentationen är ännu inte ändrad.
- Verifiering: GitHub-ändringar sparade. Källkod och testfall ska återläsas; XCTest, XcodeGen, iOS-build och fysisk iPhone-testning är inte körda i denna miljö. Ingen IPA byggd.
- Kvar: verifiera att testmålet kompilerar, kontrollera race mellan överlappande SMHI-kontroller samt besluta/implementera separat foreground-policy utan att tysta genuint nya säkerhetsvarningar.


#### Eftergranskning: baseline får inte konsumera oschemalagda varningar

- Kodgranskning av den första baseline-implementationen hittade en viktig kant: om hela aktuella mängden markerades som hanterad före kökapacitetskontrollen kunde varningar som inte fick plats i SMHI:s åttaplatser aldrig notifieras vid senare kontroll.
- Korrigerat i VADER/NotificationInboxView.swift: tidigare baseline-signaturer behålls endast så länge de fortfarande är aktiva. Nya signaturer markeras som hanterade först när motsvarande request redan finns pending eller när iOS har accepterat en ny request. Varningar som inte får plats eller vars schemaläggning misslyckas förblir nya och kan försökas igen.
- Ingen ändring av prioriteringsordning eller befintliga aktiva varningar i flödet.
- Verifiering: källkoden återlästes efter ändringen. XCTest och iOS-build är ännu inte körda.

## Förgrundspresentation – skydd mot gamla köade notiser

**Ändrat:** 2026-11-21  
**Gren:** `feature/frost-notification-audit`

### Ändringar
- `VADER/VADERApp.swift`: förgrundsdelegaten visar inte längre alla notiser automatiskt. Vanliga prognosnotiser tystas när appen är aktiv, men ligger kvar i iOS notiscenter.
- Säkerhetskritiska prognosnotiser (exempelvis aktuell frost och halkrisk) får fortfarande banner, ljud och notiscenterpresentation.
- SMHI-notiser kräver nu en igenkänd gul/orange/röd nivå, att varningen har startat, att den inte har passerat sluttiden samt att notisen schemalagts under de senaste tio minuterna. Detta ska hindra gamla SMHI-notiser som legat kvar i kön från att visas som nya vid appstart.
- `VADER/NotificationInboxView.swift`: SMHI-notisernas metadata innehåller nu nivå, start, slut och tidpunkt för schemaläggning.

### Avgränsningar och risker
- Tio minuters färskhetsgräns är en lokal presentationsregel, inte en garanti för att iOS levererar inom tio minuter.
- SMHI:s tidsstämplar måste kunna läsas av ISO-8601-parsern. Om starttid saknas eller inte kan tolkas tystas notisen i förgrunden; varningen ska fortfarande finnas i varningsflödet.
- Redan schemalagda SMHI-notiser från äldre appversioner saknar metadata och kommer därför inte att visas som banner i förgrunden. De kan fortfarande finnas i notiscenter.
- Detta löser inte att appen saknar garanterad bakgrundshämtning när den är helt avslutad. Nya SMHI-varningar kan inte upptäckas i realtid utan att appen får köra eller att en extern pushlösning införs.

### Verifiering
- Källkod uppdaterad på utvecklingsgrenen. Återläsning av de slutliga filerna och kontroll av GitHub Actions ska göras innan ändringen betraktas som byggverifierad.
- Inga fysiska iPhone-tester har genomförts i denna arbetsinsats.

## Aktuell frost vid appstart – stoppa återspelning från cache

**Ändrat:** 2026-11-21  
**Gren:** `feature/frost-notification-audit`

### Rotorsak
- Vid appstart körs `refreshFromStoredForecast()` för att återställa schemalagda prognosnotiser.
- Den tidigare logiken tillät en sparad aktuell temperatur så länge den sparade prognosen var högst två timmar gammal.
- Om den sparade temperaturen visade frost kunde appstart därför skapa en ny omedelbar frostnotis, trots att ingen ny temperatur hade hämtats i den aktuella sessionen.

### Ändringar
- `VADER/WeatherNotificationScheduler.swift`: `refresh(place:...)` markerar nu den interna reconciliation-körningen som baserad på en nyhämtad prognos och får därför utvärdera aktuell frost.
- Den publika `refreshFromStoredForecast()`, som används vid appstart och vid ändringar i bevakningslistan, återställer prognosnotiser men skickar inte en ny omedelbar aktuell-frostnotis från enbart lagrad temperatur.
- Redan schemalagda omedelbara frostnotiser bevaras av den befintliga pending-current-frost-regeln. Framtida prognosbaserade frost- och halknotiser fortsätter att schemaläggas från färsk prognos.
- `VADER/WeatherService.swift`: tog bort en redundant andra reconciliation direkt efter `refresh(place:...)`. Den andra körningen skapade en ny generationstoken och kunde ogiltigförklara den batch som just hade startats med den nyhämtade prognosen.

### Avgränsningar
- Regeln skiljer mellan en nyhämtad prognos och en återställd sparad prognos. Den bevisar inte att upstream-leverantörens temperatur är observationsmässigt färskare än själva API-svaret.
- Befintliga redan schemalagda säkerhetsnotiser raderas inte av denna ändring.
- Fortsatt fysisk testning behövs: aktuell frost vid live-refresh, appstart med gammal frost-cache, redan väntande frostnotis och flera bevakade platser.

### Verifiering
- Källkodsändringarna ska återläsas från GitHub och workflow-status kontrolleras.
- XCTest, XcodeGen, iOS-build och fysisk iPhone-testning är inte körda i denna arbetsinsats.


## SMHI-datumparser och förgrundspolicy – 2026-11-21

### Ändringar
- `VADER/SMHIWarningNotificationPolicy.swift`: lade till en gemensam Foundation-baserad datumparser som accepterar ISO-8601 med och utan fractional seconds samt SMHI:s tidszonlösa format som svensk lokal tid (`Europe/Stockholm`). Lade till ren policy för om en SMHI-notis får visas i förgrunden.
- Policyn kräver igenkänd gul/orange/röd nivå, schemaläggning högst tio minuter tidigare och inte i framtiden, giltig starttid som har inträffat samt tom eller giltig sluttid som inte passerat.
- `VADER/VADERApp.swift`: förgrundsdelegaten använder nu den testbara policyn. Säkerhetskritiska forecast-notiser har oförändrat beteende.
- `VADER/NotificationInboxView.swift`: den befintliga privata parsern är kvar tills vidare; nästa städsteg är att ersätta den med den gemensamma parsern.
- `Tests/SMHIWarningNotificationPolicyTests.swift`: lade till tester för fractional ISO8601, standard ISO8601, tidszonlös svensk lokal tid, felaktigt datum, okänd nivå, färsk aktiv varning samt stale/future/expired/malformed varningar.

### Filer
- `VADER/SMHIWarningNotificationPolicy.swift`
- `VADER/VADERApp.swift`
- `Tests/SMHIWarningNotificationPolicyTests.swift`
- `docs/DEVELOPMENT_LOG.md`

### Verifiering
- Källkod uppdaterad på `feature/frost-notification-audit`. Efterföljande återläsning och kontroll av aktuell Actions-körning krävs.
- XCTest, XcodeGen, iOS-build och fysisk iPhone-testning är inte körda i denna arbetsinsats. Ingen IPA byggd.

### Kvar
- Byt den privata parsern i `NotificationInboxView.swift` till den gemensamma implementationen.
- Kontrollera aktuell GitHub Actions-build och granska eventuella fel.
- Global notification reconciliation är fortsatt inte implementerad.


## Åtgärdade CI-kompileringsfel i notisschemaläggaren – 2026-11-21

- GitHub Actions-loggen för commit `ad324de55621cc427834a1469f505bbcb35ba6f2` visade att appens Swift-kompilering stoppades före testkörning av tre fel i `VADER/WeatherNotificationScheduler.swift`: två referenser till `frostDayKey` utanför dess lokala scope samt ett anrop till `nextTriggerDate()` på bastypen `UNNotificationTrigger`.
- `VADER/WeatherNotificationScheduler.swift`: skapade den platsunika `frostDayKey` i `schedule(...)`, där den används för att återställa deduplicering från levererade frostnotiser. Den lokala nyckeln i `makeRequests(...)` behålls för eventgenereringen.
- Bytte triggerdatumavläsningen till explicit hantering av `UNCalendarNotificationTrigger` och `UNTimeIntervalNotificationTrigger`. Okänd/omedelbar trigger får en konservativ fallback på två sekunder.
- Filer ändrade: `VADER/WeatherNotificationScheduler.swift`, `docs/DEVELOPMENT_LOG.md`.
- Verifiering före ändringen: GitHub Actions körning 44890811018 kompilerade appens källor men föll i `Run frost risk unit tests` på ovanstående tre compile errors. Därför kördes inga XCTest-fall. Ändringen är incheckad men ny CI-körning krävs.
- Ingen IPA byggd. Ingen merge.


## XCTest-målets modulimport – CI-fel åtgärdat i källkod – 2026-11-21

- GitHub Actions-run `44891250709` för HEAD `5a2a01cac8c98527227e3d0fe93b349531858ebe` kom igenom XcodeGen och appens källkodskompilering men föll i testmålets modulgenerering.
- Konkret fel: `Tests/SMHIWarningNotificationPolicyTests.swift:2:18: error: no such module 'VADER'`.
- Orsak i projektkonfigurationen: `VADER/SMHIWarningNotificationPolicy.swift` läggs uttryckligen in som källkod i testmålet via `project.yml`. Testfilen ska därför använda samma testmålsmodul som policyn, inte importera appmodulen `VADER`.
- Ändring: tog bort den överflödiga raden `@testable import VADER` från `Tests/SMHIWarningNotificationPolicyTests.swift`. Ingen produktionskod eller apparkitektur ändrad.
- Filer ändrade: `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Commit med testfix: `974aea4283f3aab51bea0fe4153299895fe1a46f`.
- Verifiering: testfilen uppdaterad via GitHub Contents API. Ny CI-körning krävs fortfarande; inga XCTest-resultat, iOS-build eller IPA är ännu verifierade.
- Ingen merge. PR #1 förblir öppen och draft.


## XCTest: korrigerad escaped interpolation i budgettest – 2026-11-21

- CI-run `44892108911` för HEAD `91d552f9396f5c2d6b43a431410ccd446bbe7020` passerade XcodeGen och kompilerade SMHI-policytestet, men stoppades av ett Swift-kompileringsfel i `Tests/WeatherNotificationBudgetTests.swift:106`.
- Felaktig stränginterpolation: testets pending-ID skapades som `"external.\\($0)"` med dubblerad backslash. Swift kunde därför inte inferera closure-argumentet.
- Korrigerat till riktig interpolation: `"external.\($0)"`. Testet skapar nu 60 unika externa identifierare och verifierar att forecast-kapaciteten kläms till noll när kön är full.
- Ändrad fil: `Tests/WeatherNotificationBudgetTests.swift`.
- Dokumentation uppdaterad i samma arbetsgren.
- Verifiering: felorsaken bekräftad i GitHub Actions-loggen och källraden återläst efter korrigering. Ny CI-körning krävs för att verifiera XCTest och fortsätta till Release-build/IPA.
- Ingen merge och ingen IPA.


## Global notisbudget – utökade multi-location-kontraktstester – 2026-11-21

- Utökade `Tests/WeatherNotificationBudgetTests.swift` med två scenarier som beskriver kontraktet för den kommande globala reconciliationen.
- Test 1 använder en gemensam pending-snapshot med två SMHI-notiser, en extern kalendernotis och en äldre Regnvakt-prognos. Prognosnamespace räknas inte som extern belastning; SMHI och annan app belastar kapaciteten. Ett samlat kandidatpool över fyra olika platser prioriterar aktuell frost och säkerhetskritisk halka framför vanlig regnprognos.
- Test 2 säkerställer att två redan väntande aktuella frostnotiser från olika platser bevaras även när ny prognoskapacitet är noll.
- Dessa är kontraktstester av den rena budget-/urvalsmodellen. De kopplar **inte** ännu in global reconciliation i `WeatherNotificationScheduler.swift`; live-flödet använder fortfarande interimistisk per-platsbudget.
- Filer ändrade: `Tests/WeatherNotificationBudgetTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Verifiering: testkällan uppdaterad via GitHub Contents API. Ny GitHub Actions-körning krävs för faktisk XCTest-kompilering och körning.
- Ingen ändring av produktionskod, ingen IPA i denna insats och ingen merge. PR #1 förblir öppen och draft.

## Global notisreconciliation – ren planmodell och namespace-skydd – 2026-11-21

- `VADER/WeatherNotificationBudget.swift`: lade till `WeatherNotificationReconciliationPlan`, en ren modell som omvandlar ett globalt urval plus en pending-/delivered-snapshot till tre uttryckliga åtgärdslistor: bevara befintlig aktuell frost, ta bort övriga gamla Regnvakt-prognosnotiser och lägga till valda nya prognosnotiser.
- Planen filtrerar strikt på `regnvakt.weather.*`. SMHI- och andra appars identifierare kan varken tas bort eller läggas till av modellen. Valda stabila identifierare schemaläggs om för att uppdatera trigger och innehåll; redan levererade och bevarade frostnotiser läggs inte till igen.
- `Tests/WeatherNotificationBudgetTests.swift`: tre XCTest-fall täcker namespace-isolering, uppdatering av stabila identifierare, bevarande av aktuell frost, deduplicering och skydd mot återläggning av levererade/externa identifierare.
- Viktig avgränsning: planmodellen är ännu inte inkopplad i `VADER/WeatherNotificationScheduler.swift`. Den aktiva schemaläggaren använder fortfarande interimistisk per-platsbudget. Detta är ett isolerat och testbart steg inför scheduler-integrationen, inte en färdig global notifieringslösning.
- Verifiering: GitHub-readback och CI/XCTest krävs. Ingen iOS-build, IPA eller fysisk iPhone-testning genomförd i denna insats.
- Ingen merge. PR #1 förblir öppen och draft.


## Global forecast-notification reconciliation integrated – 2026-11-21

- `VADER/WeatherNotificationScheduler.swift`: registered forecasts now enter one global reconciliation task instead of a sequential loop that invokes the legacy per-place scheduler.
- The global pass reads notification authorization once, then takes one pending snapshot and one delivered snapshot for all monitored locations. It builds one candidate pool, calculates capacity from external pending requests, and applies the shared deterministic priority selector.
- `WeatherNotificationReconciliationPlan` is now used by the live scheduler. It replaces only pending identifiers in `regnvakt.weather.*`, preserves already-pending current-frost alerts, and never removes or re-adds SMHI/foreign identifiers or delivered identifiers.
- Every async boundary is guarded by both the global generation token and the exact forecast-registry snapshot. Removing one watch now invalidates an in-flight global pass and starts reconciliation for the remaining registry.
- When global notifications are disabled or permission is unavailable, only Regnvakt forecast pending requests are cleaned up. SMHI remains outside this scheduler's ownership.
- Immediate current-frost evaluation is restricted to the most recently refreshed registry entry during a live refresh; restored forecasts do not replay current frost.
- The legacy single-cache migration fallback and old per-place scheduler remain in source for installations without a migrated forecast registry. The normal registered multi-location path no longer calls the per-place scheduler.
- Files changed: `VADER/WeatherNotificationScheduler.swift`, `docs/DEVELOPMENT_LOG.md`.
- Verification: GitHub Contents API writes completed and readback is required. No XCTest, XcodeGen, iOS build, simulator/device test, or IPA has been run in this environment. CI status must be checked for the resulting HEAD.
- Known follow-up: add targeted tests for global registry-generation invalidation and multi-location orchestration; inspect whether current-frost preservation should remain enabled when only the frost-specific preference is toggled off. Do not merge until CI and device scenarios pass.
- No merge. PR #1 remains open and draft.


## Global reconciliation capacity regression coverage – 2026-11-21

- `VADER/WeatherNotificationBudget.swift`: extracted `selectionCapacity` as a pure policy function. It reserves capacity for pending current-frost alerts that are preserved by the reconciliation plan but absent from the fresh candidate pool, without double-counting preserved alerts that are represented as candidates.
- `VADER/WeatherNotificationScheduler.swift`: global reconciliation now calls the tested capacity function before selecting new candidates.
- `Tests/WeatherNotificationBudgetTests.swift`: added three cases for missing preserved-frost candidates, represented candidates, and capacity overflow.
- CI investigation: run for commit `ccaf23c` failed in Swift compilation due to an incorrectly escaped key-path expression; the source was corrected in subsequent commit `7a9e8e0`. A separate run on `e84b1e6` reached the test step but could not find the configured iPhone 16 simulator on the `macos-15-intel` runner. The run for `7a9e8e0` was still in progress at the time of this entry.
- Files changed in this follow-up: `VADER/WeatherNotificationBudget.swift`, `VADER/WeatherNotificationScheduler.swift`, `Tests/WeatherNotificationBudgetTests.swift`, and this log.
- Verification: GitHub Contents API writes and readbacks only. New XCTest cases have not yet run. No current IPA or physical-device verification.
- Next: inspect the CI result for the current head; resolve the simulator destination/runtime mismatch if it persists; then add generation/removal race coverage. No merge.


## Immediate frost location scoping – 2026-11-21

- `VADER/WeatherNotificationScheduler.swift`: live-refresh entry point now passes the exact location identifier that produced the fresh forecast into the global batch. Immediate current-frost evaluation is limited to that location, rather than inferring the triggering location from the newest registry timestamp (which could be ambiguous for concurrent/equal-time updates).
- Restored-forecast reconciliation and watch-removal reconciliation explicitly pass no immediate-frost location, so cached forecasts cannot generate a new immediate alert.
- Verification update: CI run `44895521089` for commit `7a9e8e0` completed its XCTest step successfully and proceeded to the iOS device build. This validates the scheduler syntax correction, but does not include the subsequently added capacity tests or the explicit live-location scoping change.
- Files changed: `VADER/WeatherNotificationScheduler.swift`, this log.
- Current changes still require CI verification. No merge and no IPA from the latest code.


## Reconciliation edge-case tests – 2026-11-21

- `Tests/WeatherNotificationBudgetTests.swift`: added coverage proving that only identifiers which are both pending and explicitly marked for preservation remain preserved; stale/non-pending frost identifiers cannot enter the preserved list.
- Added a delivered-current-frost case to ensure a delivered identifier is not accidentally represented as a pending preserved request.
- These are pure model tests; they do not replace end-to-end tests of `UNUserNotificationCenter` orchestration.
- Verification: source write and GitHub readback; XCTest for this exact commit is pending CI.
- No production source changed in this step. No IPA, physical-device test, or merge.


## Explicit policy for preserving current-frost notifications – 2026-11-21

- Extracted pending current-frost preservation into `WeatherNotificationBudget.preservedPendingCurrentFrostIdentifiers`.
- The policy preserves only identifiers in the Regnvakt forecast namespace that belong to an exact currently registered location and only while the frost-watch preference is enabled.
- `WeatherNotificationScheduler.reconcileGlobally` now uses this shared policy instead of maintaining its own inline prefix filter.
- Added XCTest coverage for multiple registered locations, a removed location, foreign SMHI identifiers, unrelated forecast types, and the frost preference being disabled.
- Files changed: `VADER/WeatherNotificationBudget.swift`, `VADER/WeatherNotificationScheduler.swift`, `Tests/WeatherNotificationBudgetTests.swift`, this log.
- Verification: GitHub writes completed. CI must run against the resulting code commit; no local Xcode execution or physical-device test is available in this workflow.
- No merge. PR #1 remains open and draft. No signed IPA or device installation has been verified.


## Serialized cleanup when removing a monitored location – 2026-11-21

- `WeatherNotificationScheduler.removeNotifications` now commits the registry removal and rotates the global generation token synchronously, then performs notification-center cleanup in one async sequence.
- The sequence removes the removed location's pending requests, then delivered notifications, and only then starts reconciliation for the remaining registry.
- Every async boundary checks the removal generation token. If a newer refresh/reconciliation supersedes cleanup, the stale cleanup exits rather than touching notifications created by the newer state.
- `WeatherService.setMonitoring` and `removePlace` no longer launch a second immediate reconciliation after calling `removeNotifications`. This removes duplicate global batches and prevents an old asynchronous removal callback from deleting a newly re-added request with the same stable identifier.
- Files changed: `VADER/WeatherNotificationScheduler.swift`, `VADER/WeatherService.swift`, this log.
- Verification: source changes committed to the feature branch; GitHub Actions must verify Swift concurrency/API compilation, XCTest, Release build and IPA packaging. No physical-device test in this step.
- No merge. PR #1 remains open and draft.

- Follow-up correction before final CI verification: normalized the Swift key-path expression in the async pending-request filter. The branch head includes this correction; the workflow run for the preceding commit is not sufficient to verify the final source.


## Delivered-alert cleanup when a removed place races a newer batch – 2026-11-21

- Tightened removal cleanup so a superseded cleanup never removes pending requests after a newer global scheduling generation has started.
- Delivered alerts for the removed location are now cleared even when another location's refresh supersedes the cleanup while the delivered-notification snapshot is being fetched. Such delivered alerts are stale by definition once that monitored location is removed.
- Extracted exact location-namespace filtering into `WeatherNotificationBudget.forecastIdentifiers`; the trailing separator prevents coordinate-prefix collisions and excludes SMHI/other notification owners.
- Added an XCTest covering exact location matching, coordinate-prefix collision, and namespace isolation.
- Files changed: `VADER/WeatherNotificationBudget.swift`, `VADER/WeatherNotificationScheduler.swift`, `Tests/WeatherNotificationBudgetTests.swift`, this log.
- Verification: awaiting GitHub Actions for the latest branch head. Previous commit `508f2e5` passed 52 tests and IPA packaging; this change is not yet verified.
- No merge; PR #1 remains open and draft.


## CI follow-up – exact location identifier test correction – 2026-11-21

- Inspected failed workflow logs rather than relying on the red status alone.
- The failed run tested an earlier test revision using shorthand coordinates (for example `60,10`), while production location identifiers are normalized to four decimal places (for example `60.0000_10.0000`).
- Updated regression test on the current branch head to use the production identifier format. The current branch head is `07cebfc006c3665442533e3a42b55e896939a7fa`; a CI run against this exact head is still required.
- The failure was in the new test fixture's coordinate format, not evidence of a production-code failure. Do not mark the change verified until the current-head run passes.


## Namespace-ägarskap vid full rensning – 2026-11-21

- Granskning mot `docs/NOTIFICATION_RECONCILIATION_DESIGN.md` visade att `WeatherNotificationScheduler.removeAll()` även raderade väntande och levererade `smhi.*`-notiser, trots att SMHI äger det namespace:t och designregeln säger att prognosschemaläggaren aldrig ska radera det som bieffekt.
- Metoden är inte anropad från nuvarande appflöde, men korrigeras ändå för att göra ägarskapsgränsen säker även vid framtida återanvändning: den tar nu endast bort `regnvakt.weather.*`. Masterinställningen och `SMHIWarningService` fortsätter ansvara för uttrycklig SMHI-rensning.
- Berörda filer: `VADER/WeatherNotificationScheduler.swift`, `docs/DEVELOPMENT_LOG.md`.
- Verifiering: CI för föregående commit `d23a5b9` pågår (build #700) vid ändringstillfället. Ny CI-körning krävs för kodändringen. Ingen fysisk iPhone-testning genomförd.
- Status: kodändring committas separat på `feature/frost-notification-audit`; PR #1 lämnas öppen som draft.


## Testbar namespacefiltrering för full prognosrensning – 2026-11-21

- Den tidigare korrigeringen av `removeAll()` använde direkt prefixfiltrering. Nu är namespace-regeln även extraherad till den rena funktionen `WeatherNotificationBudget.forecastIdentifiers(in:)`, så samma ägarskapsregel kan testas utan `UNUserNotificationCenter`.
- `WeatherNotificationScheduler.removeAll()` använder den testade funktionen för både väntande och levererade notiser. SMHI och andra namespace ingår inte i resultatet.
- Nytt test: `testFullForecastCleanupSelectsOnlyRegnvaktNamespace`, med blandade Regnvakt-, SMHI-, kalender- och externa identifierare.
- Berörda filer: `VADER/WeatherNotificationBudget.swift`, `VADER/WeatherNotificationScheduler.swift`, `Tests/WeatherNotificationBudgetTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Build #702 verifierade föregående commit `eeab707`: tester, iOS device Release build, osignerad IPA och artifact upload lyckades. Denna nya test-/kodändring kräver en separat CI-körning.
- Ingen fysisk iPhone-testning genomförd; PR #1 förblir öppen som draft.

## Skydd mot föråldrade bevakningshämtningar – 2026-11-21

- Granskning av `WeatherViewModel.setMonitoring` visade att en Open-Meteo-hämtning kunde fortsätta efter att användaren stängt av eller tagit bort platsen. När svaret kom kunde den gamla uppgiften anropa `WeatherNotificationScheduler.refresh(...)` och återregistrera prognosen.
- Varje ändring av bevakningsläget får nu ett eget request-ID. Endast den senaste hämtningen får uppdatera schemaläggaren.
- Innan prognosen skrivs kontrolleras att platsen fortfarande är bevakad, fortfarande finns bland sparade platser och har samma koordinater som hämtningen startades med. Felstatus från en gammal hämtning ignoreras också.
- `removePlace` invaliderar uttryckligen pågående hämtningar för platsens UUID.
- Berörd fil: `VADER/WeatherService.swift`.
- Commit: `3b8291693a802d696503c6d0b0f5e5ddece6cccb`.
- Verifiering: ändringen är pushad till `feature/frost-notification-audit`. CI för denna commit måste inväntas; ingen lokal Xcode/iOS-build eller fysisk iPhone-test har genomförts i denna arbetsmiljö.
- Kvarstår: täckning med testbar ren request-generation-helper eller integrerat test, samt verifiering av snabb av/på-växling och borttagning på riktig enhet.

## Skydd även i bakgrundshämtning för övriga bevakade orter – 2026-11-21

- Fortsatt granskning visade en andra väg till samma race: `loadWeather` hämtar prognoser för övriga bevakade orter sekventiellt. Under varje nätverks-`await` kan en ort stängas av eller tas bort, medan den gamla listan `otherPlaces` fortfarande innehåller den.
- Efter varje hämtning kontrolleras nu att huvudväderförfrågan fortfarande är aktuell, att ortens UUID fortfarande är bevakad och sparad samt att koordinaterna inte har ändrats innan schemaläggaren uppdateras.
- Därmed skyddas både den separata aktiveringshämtningen i `setMonitoring` och bakgrundsuppdateringen av övriga bevakade orter.
- Berörd fil: `VADER/WeatherService.swift`.
- Commit: `f7982002d98e0031e6474ea5f9df413535c1cb0f`.
- Verifiering: kodändringen är pushad; CI för den nya committen inväntas. Ingen fysisk iPhone-testning genomförd.

## Global notisstatus behåller schemaläggningsfel – 2026-11-21

- Granskning av den inkopplade `reconcileGlobally` visade att ett misslyckat `UNUserNotificationCenter.add` skrev ett felmeddelande, men att slutstatusen därefter ovillkorligen skrev en generell framgångstext. Det kunde dölja att en eller flera notiser inte accepterats av iOS.
- Den globala avstämningen räknar nu misslyckade tillägg och behåller ett tydligt felstatusmeddelande efter den slutliga pending-avläsningen. Den visar samtidigt det faktiska antalet väntande prognosnotiser separat via den befintliga räknaren.
- Uppdaterad `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`: dokumentets toppstatus beskriver nu den faktiska globala integrationsvägen. Ett nytt avsnitt skiljer aktuell implementation från historiska anteckningar och redovisar kvarstående fysisk enhetsverifiering.
- Berörda filer: `VADER/WeatherNotificationScheduler.swift`, `docs/NOTIFICATION_RECONCILIATION_DESIGN.md`, `docs/DEVELOPMENT_LOG.md`.
- Kodcommit: `0c03c3a7be360c3a85f0a171b3c9a00048d19198`. Dokumentationscommit: `27e42015d7c59560f7983e35575e042a89c27c8a`.
- Verifiering: ändringarna är pushade till `feature/frost-notification-audit`; CI för kodcommitten inväntas. Ingen fysisk iPhone-testning genomförd.


## Skydd mot föråldrad fullständig notisrensning – 2026-11-21

- Kodgranskning hittade att `removeAll()` invaliderade den aktiva schemaläggningen, men dess två fördröjda callbacks saknade generationskontroll. Om en ny prognos hann schemaläggas innan callbacken kördes kunde den gamla rensningen ta bort även de nya Regnvakt-notiserna.
- Både väntande och levererade notiser kontrollerar nu att rensningens token fortfarande är aktuell innan namespace-rensningen genomförs. En nyare schemaläggning gör därmed gamla callbacks verkningslösa.
- Rensningen är fortsatt begränsad till `regnvakt.weather.*`; SMHI och andra appar påverkas inte.
- Berörd kodfil: `VADER/WeatherNotificationScheduler.swift`.
- Kodcommit: `7b48708b064282f8571f45f0e8f3ea360306cbb4`.
- Verifiering: Build #715 kördes mot exakt kodcommit `7b48708b064282f8571f45f0e8f3ea360306cbb4` och slutfördes med `success`. Samtliga 54 XCTest passerade (0 fel): FrostRiskRules 4, SMHIWarningNotificationPolicy 12, WeatherNotificationBudget 33 och WeatherWatchRules 5. iOS device Release build, osignerad IPA-paketering och artifact-upload lyckades.
- CI-artifact: `Regnvakt-unsigned-IPA`, artifact ID `14718376969`, SHA-256 `3a941878618ebc6b58b06d26d5c59aad3d75509712a7d009d2dbcd0c5856010d`. Artifact är osignerad och kan inte installeras utan signering/provisioning.
- Två icke-blockerande AppIntents-metadata-varningar förekom eftersom appen inte länkar AppIntents.framework.
- Ingen fysisk iPhone-testning eller verifiering av faktisk notisleverans genomförd.
- PR #1 lämnas öppen som draft; ingen merge eller produktionsändring.


## Skydd mot föråldrade SMHI-hämtningar vid platsbyte – 2026-11-21

- Granskning av SMHI-flödet visade att parallella `checkAndNotify`-anrop saknade generationskontroll för plats-/bevakningssnapshoten. En långsam äldre SMHI-begäran kunde därför fortsätta efter en nyare uppdatering och skriva över varningsstatus eller fortsätta mot notisschemaläggningen med gamla koordinater.
- Varje SMHI-uppdatering får nu en generation innan asynkron hämtning startar. Resultat från äldre generationer avbryts efter nätverks-/behörighets-/notiscenter-awaits och innan ytterligare varningsnotiser behandlas.
- Den befintliga notis-epochen för av/på-inställningar är separat och oförändrad; generationsskyddet ersätter inte behörighets- eller avstängningskontrollerna.
- Lagt till regressionstest för aktuell, äldre och saknad generation.
- Berörda filer: `VADER/WeatherService.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`.
- Kodcommits: `d2498de3f49550cafba6780c5456695c0c8f230f`, `9bdbc7845f552564b7cc45a8f25ea8936125a25f`, `90bf0d0c3d8077974a2cb3de6ef1261e4bdd766f`.
- CI-hinder före ändringen: Build #716 mot dokumentationscommit `b88f906` stoppade i teststeget eftersom GitHub-runnern inte hade någon tillgänglig iPhone 16-simulator (xcodebuild exit 70). Loggen visar inte ett XCTest-fel; testkörning och IPA-bygge hoppades över. Tidigare Build #715 passerade 54/54 tester och IPA-paketering på commit `1ae4f70`.
- Status: ny kod är pushad till `feature/frost-notification-audit`; ny CI krävs för exakt kodrevision. Ingen fysisk iPhone-testning genomförd. PR #1 förblir öppen som draft.


## Korrigering av testbar SMHI-generationsregel – 2026-11-21

- CI #717–#720 visade kompileringsfel i regressionstestet för generationsskyddet. Testmålet inkluderar inte hela NotificationInboxView.swift, där SMHIWarningService ligger, och ska därför inte referera direkt till den appinterna tjänsten.
- Flyttat den rena jämförelsen av generation och lagrat generationstoken till SMHIWarningNotificationPolicy, som redan ingår explicit i testmålet. SMHI-tjänsten använder nu samma policyfunktion i sin runtime-kontroll.
- Regressionstestet testar policyn direkt och är därmed frikopplat från appens UI-/notistjänst.
- Berörda filer: VADER/SMHIWarningNotificationPolicy.swift, VADER/NotificationInboxView.swift, Tests/SMHIWarningNotificationPolicyTests.swift, docs/DEVELOPMENT_LOG.md.
- CI-felorsak verifierad i loggar: #717 rapporterade saknad beginCheck vid den tidigare mellanliggande committen; #718–#720 rapporterade att SMHIWarningService inte var tillgänglig från testmålet. Detta är Swift-mål-/källkonfiguration, inte simulatorbrist.
- Ny CI-körning krävs för att verifiera korrigeringen. Tidigare verifierade 54/54 tester på commit 1ae4f70 gäller inte den här ändringen.
- Ingen fysisk iPhone-testning genomförd. PR #1 förblir draft och ingen merge görs.


## Framtida utvecklingsetapp: vindradar med strömlinjer – 2026-11-21

- Användaren vill att idén om en vindvisualisering inspirerad av Earth Nullschool sparas, men att pågående arbete med vädervakter och SMHI-notiser fortsätter först. Ingen vindradarändring ska påbörjas i denna etapp.
- Befintlig grund i `VADER/RadarMapView.swift`: vindfält hämtas från Open-Meteo med 81 geografiska provpunkter; skärmpositioner interpoleras till ett 12 × 10-fält; `WindFieldOverlay` ritar 64 animerade partiklar via SwiftUI Canvas och TimelineView med 8 uppdateringar/s. Vindstyrka och byvind är separerbara lager.
- Framtida mål: när etappen prioriteras, förbättra den geografiska tätheten och vektorfältsinterpoleringen, skapa mjukare och mer varierade partikelströmmar, skala animationen efter enhetens prestanda och säkerställa att fältet följer kartans panorering/zoom utan att förlora geografisk korrekthet.
- Färgskalan ska vara bunden till faktiska vindhastigheter. Visualiseringen får inte antyda högre dataupplösning än vädermodellen levererar. Behåll tydlig skillnad mellan medelvind och byvind.
- Föreslagen arbetsordning: (1) granska datakällans upplösning och provpunkternas geografiska täckning, (2) förbättra interpolation och kantbeteende, (3) förbättra partikelanimation och färgskala, (4) profilera prestanda och testa panorering/zoom på fysisk iPhone.
- Status: sparad som framtida backlogg. Ej implementerad, ej byggd och ej testad. Pågående prioritet kvarstår: SMHI-generationsskydd, notisdeduplicering och verifiering av CI.


## Slutlig frikoppling av SMHI-generationsregressionstest – 2026-11-21

- Efter att policyn flyttats till SMHIWarningNotificationPolicy återstod två äldre testanrop som fortfarande pekade på SMHIWarningService. CI #724 bekräftade dessa två kvarvarande referenser som kompileringsfel.
- Båda testanropen använder nu den rena policyfunktionen. Testfilen har inga referenser kvar till SMHIWarningService.
- Berörda filer: Tests/SMHIWarningNotificationPolicyTests.swift och docs/DEVELOPMENT_LOG.md.
- CI #724 mot 9ab31e7 stoppade vid kompilering av VADERTests med två Cannot find SMHIWarningService in scope-fel; inga XCTest kördes och IPA-bygget hoppades över.
- Denna korrigering är pushad separat; CI för den nya committen måste inväntas. Ingen fysisk iPhone-testning genomförd.


## Förstärkt generationsskydd runt SMHI-deduplicering och notisschemaläggning – 2026-11-21

- Granskning efter grön CI #727 (55/55 tester) hittade ett kvarvarande asynkront race: en äldre kontroll kunde bli inaktuell medan den väntade på actor-anrop för att uppdatera dedupliceringsbaseline eller förbereda schemalagda signaturer. Ett gammalt `UNUserNotificationCenter.add` kunde också slutföras efter att en nyare platskontroll startat.
- SMHI-gate:ns `newlyActiveSignatures` och `prepare` kräver nu både rätt notis-epoch och aktuell generationsnyckel innan de får ändra dedupliceringstillståndet.
- Runtime kontrollerar generationen igen mellan actor-anropen. Efter ett lyckat `center.add` kontrolleras generationen på nytt; om svaret hunnit bli inaktuellt tas den just tillagda väntande notisen bort och claimen släpps.
- Berörd fil: `VADER/NotificationInboxView.swift`.
- Baslinje före denna ändring: CI #727 på commit `2ff3228f0f0c21e542f63d737422ed3a2914025f` passerade 55/55 XCTest, iOS Release-build, osignerad IPA-paketering och artifact-upload. Artifact ID `14722002531`, SHA-256 `3d9dcaa2a89812eea05f2c23323b6a6ad92a7a043d06a8a0abe1ee2be0230a19`.
- Den nya race-fixen kräver en ny CI-körning. Ingen fysisk iPhone-testning eller faktisk push-/lokalnotisleverans verifierad.


## Testbar SMHI-varningslivscykel – 2026-11-21

- Efter grön CI #728 och #729 (inklusive generationsskydd efter actor-await och efter UNUserNotificationCenter.add) har SMHI-baslinjens livscykel gjorts explicit och testbar i `SMHIWarningNotificationPolicy`.
- Ny ren funktion `activeWarningTransition` returnerar både nyligen aktiva signaturer och den baseline som ska sparas. Avslutade signaturer tas bort; en varning som senare återkommer blir därmed ny igen. Första observationen etablerar baseline utan att återspela redan aktiva varningar.
- SMHI-gate:ns runtime använder samma policyfunktion för att uppdatera baseline.
- Tre XCTest tillagda: första observation utan notis, avslutad varning tas bort ur baseline och återkommande varning blir ny.
- Berörda filer: `VADER/SMHIWarningNotificationPolicy.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Föregående CI #728/#729 passerade samtliga steg; ny CI krävs för denna livscykeländring. Ingen fysisk enhetstestning genomförd.


## Invalidering när ingen SMHI-plats återstår – 2026-11-21

- Granskning av platsväxlingsflödet hittade ett sista race i grenen där inga koordinater återstår: notiserna rensades och statusen sattes till tom plats, men en äldre nätverkskontroll behöll sin aktuella generationsnyckel och kunde senare skriva över statusen med data från den tidigare platsuppsättningen.
- Den tomma platsgrenen invaliderar nu först alla äldre SMHI-kontroller via en ny generation och rensar därefter SMHI-notiserna. Den separata notis-epochen fortsätter skydda schemaläggningen.
- Berörd fil: VADER/WeatherService.swift.
- Kodcommit: 6a5ade3901bfa9aa0347f0e33d5793c59adf4454.
- Verifiering: ny CI krävs för denna ändring. CI #730–#733 för tidigare commits var fortfarande pågående/köade vid granskningen; inga resultat för denna commit finns ännu. Ingen fysisk iPhone-testning genomförd.
- PR #1 förblir öppen som draft. Ingen merge eller produktionsändring.


## Återförsök för SMHI-varningar utanför notiskön – 2026-11-21

- Kodgranskning av åttaplatserreserven hittade att den aktiva varningsbaslinjen inkluderade alla nytillkomna varningar direkt vid första kontrollen. Om fler än åtta varningar blev aktiva samtidigt kunde de lägre prioriterade varningarna därför falla utanför kön och ändå markeras som hanterade. De skulle då inte bli aktuella igen vid nästa kontroll.
- Policyn ändrad: när en baslinje redan finns behålls endast signaturer som fortfarande är aktiva och redan fanns i föregående baslinje. Nytillkomna signaturer ligger kvar utanför baslinjen tills runtime registrerar dem efter att iOS accepterat notisen eller återfunnit en befintlig pending-notis.
- Första observationen behåller fortsatt hela aktuella mängden som baslinje utan att skicka historiska varningar. Avslutade varningar tas fortsatt bort, så en senare återkomst blir ny.
- Nytt XCTest simulerar att en nytillkommen varning inte får plats i första kön, förblir berättigad vid nästa kontroll och blir hanterad först efter accepterad notis. Testet för återkomst uppdaterat till den nya ack-baserade semantiken.
- Berörda filer: VADER/SMHIWarningNotificationPolicy.swift, Tests/SMHIWarningNotificationPolicyTests.swift, docs/DEVELOPMENT_LOG.md.
- Kodcommits: 3ec7866d49f62d24a2fbbd0265b503ef0d53ddf8 och 05f4cce3d2542e20c20c8954b2e5598937caa5b6.
- Verifiering: CI för de här ändringarna krävs. Tidigare CI #730–#735 var fortfarande köade/pågående vid granskningen; ingen av dem verifierar denna kod.
- Ingen fysisk iPhone-testning, ingen signerad IPA och ingen merge. PR #1 förblir öppen som draft.


## Generationsskydd även vid SMHI-baslinjens kvittens – 2026-11-21

- En eftergranskning av den nya återförsökslogiken hittade att baslinjen kvitterades via actor-metoden `recordBaselineSignature` efter att ett notistillägg accepterats eller en väntande notis återfunnits. Metoden kontrollerade tidigare bara notis-epochen.
- En ny platskontroll kan starta medan föregående kontroll väntar på actor-anrop. En gammal kontroll kunde då lägga in en signatur från den tidigare platsuppsättningen i den nya kontrollens baseline och i värsta fall dölja en relevant varning.
- Baslinjekvittensen kräver nu både aktuell notis-epoch och aktuell SMHI-kontrollgeneration. Samma kontroll gäller både återfunnen pending-notis och lyckat notistillägg.
- Berörd fil: `VADER/NotificationInboxView.swift`.
- Kodcommit: `b79e6387578cd48a3ab9fbc5265929d14d115046`.
- Verifiering: CI för denna commit inväntas. Befintligt policytest för generationsjämförelse täcker den rena regeln, men actor-/notisflödet behöver fortfarande verifieras via CI och senare fysisk iPhone-testning.
- PR #1 förblir öppen som draft. Ingen merge eller signerad IPA.


## Frigör SMHI-notiskrav när varning upphör – 2026-11-22

- Granskning av notis-gate:ns livscykel hittade att den persistenta signaturmängden begränsades till aktuella varningar, men den in-memory-mängd som blockerar dubbla schemaläggningar bara åldersrensades. En varning som upphörde kunde därför ligga kvar som redan schemalagd i minnet och blockera ett nytt försök om samma varningssignatur senare återkom.
- Gate:ns aktiva schemaläggningsanspråk filtreras nu mot den aktuella mängden aktiva signaturer vid varje förberedelse. Inaktiva anspråk frigörs samtidigt som nyligen accepterade, fortfarande aktiva varningar fortsätter skyddas mot dubbletter.
- Ren policyfunktion tillagd för filtreringen samt XCTest som verifierar att en avslutad signatur släpps ur anspråksmängden.
- Berörda filer: `VADER/SMHIWarningNotificationPolicy.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Kodcommits: b079914997de84db49b14a6be585605523733a31, e55d1b1fb1ac4f6bd719833886e1a39e0f74e212 och 5da0f062a584f4b62537bac48dc56c2e5ed7fb1a. Dokumentationscommit tillkommer.
- Verifiering: CI startas av de nya kodcommitsen. Senast tidigare verifierade kodcommit b79e6387 hade 59/59 XCTest och fullständig Release/IPA-kedja. Ingen fysisk iPhone-testning genomförd.
- PR #1 förblir öppen som draft; ingen merge eller signerad IPA.


## Stabil SMHI-identitet i notishistoriken – 2026-11-22

- Granskning av `eventFingerprint` visade att SMHI-notiser föll tillbaka på rubrik och brödtext. Eftersom text och varningsnivå kan ändras under samma varningsförlopp kunde en och samma SMHI-varning visas flera gånger, samtidigt som två olika varningar med identisk text riskerade att slås ihop.
- SMHI-poster dedupliceras nu med den officiella varningsområdesidentiteten (`warningID`) och starttid (`start`). Severity och notifieringstext påverkar inte längre identiteten. Saknas identitetsfält används befintlig generell fallback.
- Ren policyfunktion tillagd med tester för samma varning efter text-/nivåändring, separat område, separat varningsepisod och saknad identitet.
- Berörda filer: `VADER/SMHIWarningNotificationPolicy.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Kodcommits: `aff843c4fdf2cad96ca340fb8f25931b1841bbbc`, `b6b91ead0e9d4fa651a41a83cc28f5d9a3029e10`, `77e2af68c53eee4f3b718fb151a893228af4400d`.
- Verifiering: CI-körningar #745–#747 har startats för kodcommitsen och står i kö vid dokumentationstillfället. Senaste tidigare verifierade kodcommit `5da0f062` passerade 60 XCTest samt iOS Release-bygge och skapade unsigned IPA. Ingen fysisk iPhone-testning genomförd.
- PR #1 förblir öppen som draft; ingen merge, ingen signerad IPA.


## Rättning efter CI-kompileringsfel i SMHI-fingeravtryck – 2026-11-22

- CI för commits `aff843c4`, `b6b91ead` och `77e2af68` visade ett kompileringsfel: XCTest och inkorgskoden anropade `smhiEventFingerprint`, men hjälpfunktionen hade inte kommit med i policyfilen. Detta var ett faktiskt kodfel, inte ett simulator- eller runnerfel.
- Funktionen har nu lagts till i `VADER/SMHIWarningNotificationPolicy.swift`. Den returnerar en stabil identitet av SMHI-varnings-ID och starttid, och `nil` när obligatoriska identitetsfält saknas så att anroparen kan använda generell fallback.
- Rättningscommit: `f9dbdae872c74aff72ee259b131ca4cf8c74d9ab`.
- Verifiering: CI #749 har startats för rättningen och står i kö. #746–#748 misslyckades vid kompilering av testerna. Ingen IPA från den nya ändringen är verifierad. Senaste fullständigt godkända kod/IPA är fortfarande commit `5da0f062` (60 XCTest och unsigned IPA).
- PR #1 förblir öppen som draft; ingen merge eller fysisk iPhone-testning.


## Korrigera stränginterpolering i SMHI-identiteten – 2026-11-22

- Källgranskning efter den första rättningen upptäckte att interpoleringen i fingeravtryckssträngen hade dubbla escape-tecken. Den skulle då ha skapat en bokstavlig sträng i stället för att inkludera varnings-ID och starttid.
- Interpoleringen är korrigerad till normal Swift-interpolering i `VADER/SMHIWarningNotificationPolicy.swift`.
- Commit: `19c07fc2c64cfff36e8fe4c2556f15af86ceff5e`.
- CI för denna korrigering inväntas. Ingen ny IPA eller godkänd testkörning för den här ändringen ännu.


## Skydd mot inaktuella parallella uppdateringar i notisinkorgen – 2026-11-22

- Granskning visade att användaren kunde starta flera inkorgsuppdateringar genom upprepade tryck på Uppdatera. Eftersom varje uppdatering innehåller flera asynkrona hämtningar kunde ett äldre anrop avslutas sist och skriva över nyare varningar, levererade notiser eller väntande notiser.
- Inkorgen använder nu en unik generation per laddning och kontrollerar generationen efter varje asynkron gräns innan resultat publiceras. Endast den senast startade uppdateringen får ändra vyn. Ett fel i aktuell SMHI-hämtning tömmer också tidigare varningslista i stället för att visa gammal data som om den fortfarande vore aktuell.
- Generationsregeln ligger i en ren policyfunktion och har ett XCTest som verifierar att äldre laddningar avvisas.
- Berörda filer: `VADER/NotificationInboxView.swift`, `VADER/SMHIWarningNotificationPolicy.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Kodcommits: `fc963d3d62c8496998c263517b3421e41df742b1`, `524583faaefff10fc1fabe07c794b86b4f51aa98`, `884123ea144d899503a5ff3d2858118a48fa6591`, `daddaa3338079f040ee541aeef87fd574f60c5c1`.
- Verifiering: CI för de senaste ändringarna inväntas. Tidigare fel i SMHI-fingeravtryckets kompilering har korrigerats i commit `19c07fc2`; körningarna för efterföljande commits behöver visa grön status innan detta betraktas som verifierat. Ingen ny IPA eller fysisk iPhone-testning.

## Samma stabila händelseidentitet i SMHI-schemaläggning och inkorg – 2026-11-22

- Källgranskningen visade att inkorgen deduplicerade SMHI-notiser med varningsområdets ID och starttid, medan schemaläggarens signatur även innehöll varningsnivå och rubrik.
- En ändrad nivå eller rubrik kunde därför ge samma varningshändelse en ny schemaläggningsidentitet och orsaka en upprepad pushnotis.
- Schemaläggarens claim-signatur och deterministiska notis-ID använder nu samma policyfingeravtryck som inkorgen: SMHI-varningsområdets identitet plus starttid.
- Berörd kodfil: `VADER/NotificationInboxView.swift`. Befintlig policyfunktion i `VADER/SMHIWarningNotificationPolicy.swift` återanvänds. Befintliga XCTest för stabil identitet täcker att olika områden och olika starttider hålls åtskilda.
- Notering vid uppgradering: tidigare sparade signaturer med den äldre nivån/rubrik-baserade formen matchar inte den nya formen. En aktiv varning kan därför i vissa fall kvalificera sig för en engångsnotis efter uppdateringen. Därefter används den stabila identiteten.
- Verifiering: kodändringen är incheckad; CI och IPA för den nya committen inväntas. Ingen fysisk iPhone-testning.

## Halkrisk som redan nått förvarningstid – 2026-11-22

- Användarens symptom: ingen halknotis när appen är stängd, men en färsk halknotis dyker upp när appen öppnas.
- Källgranskning visade att prognosbaserade frost-/isnotiser beräknade aviseringsögonblicket som händelsetid minus vald förvarning. Om den tidpunkten redan hade passerat (eller låg inom 30 sekunder) kastades händelsen bort, även när det var en säkerhetskritisk frost-/halkrisk.
- Ny policy gör att säkerhetskritiska händelser vars förvarningstid redan passerat schemaläggs omedelbart som lokal iOS-notis. Vanliga prognosnotiser påverkas inte. Omedelbar identitet använder händelsens svenska kalenderdag så uppdaterade prognoser inte skapar en ny dubblett samma dag.
- Tillagd ren policyfunktion och fyra XCTest för passerad förvarningstid, framtida förvarningstid, vanliga prognoser och redan omedelbara händelser.
- Berörda filer: `VADER/WeatherNotificationScheduler.swift`, `VADER/WeatherNotificationBudget.swift`, `Tests/WeatherNotificationBudgetTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- Begränsning: appen saknar fortfarande en registrerad opportunistisk bakgrundsuppdatering. iOS kan leverera redan schemalagda lokala notiser när appen är stängd, men appen kan inte upptäcka helt nya prognosändringar efter att den slutat köras utan bakgrundskörning. iOS garanterar inte heller bakgrundskörning efter att användaren tvångsavslutat appen.
- Verifiering: ändringen är incheckad; CI och ny IPA inväntas. Fysisk iPhone-testning krävs för att bekräfta leverans i låst/stängd app.

## Bakgrundsuppdatering för väderbevakningar – 2026-11-22

- Appen saknade registrerad `BGAppRefreshTask`, trots att bakgrundsramverket importerades. Nya prognosändringar kunde därför i praktiken upptäckas först när appen öppnades eller användaren uppdaterade manuellt.
- Registrerat opportunistisk bakgrundsuppdatering med identifieraren `app.walnut8211.vadra.weather-refresh`, schemalagd med tidigast start efter 30 minuter. Vid körning hämtas nya prognoser för samtliga uttryckligen bevakade platser och schemaläggaren uppdaterar lokala aviseringar.
- Bakgrundsarbetet kontrollerar på nytt att platsen fortfarande är bevakad efter nätverksanropet. Misslyckad hämtning behåller tidigare giltiga prognoser och schemalagda aviseringar.
- XcodeGen-konfigurationen deklarerar `BGTaskSchedulerPermittedIdentifiers` och `UIBackgroundModes: fetch`.
- Berörda filer: `VADER/VADERApp.swift`, `VADER/WeatherService.swift`, `project.yml`.
- Viktig plattformsbegränsning: iOS bestämmer själv när en BGAppRefreshTask körs. Det är opportunistiskt, inte en realtids- eller leveransgaranti. iOS kör normalt inte appens bakgrundsuppgifter efter att användaren tvångsavslutat appen. Redan schemalagda lokala notiser ska däremot kunna levereras oberoende av appens körstatus.
- Verifiering: CI för ändringarna inväntas. Kräver fysisk iPhone-testning med appen i bakgrunden och efter tvångsavslut för att bekräfta plattformsbeteendet.


## Rättning av XcodeGen-konfiguration för bakgrundsuppdatering – 2026-11-22

- CI #766 och #767 stoppade vid `xcodegen generate` med `Decoding failed at "path": Nothing found`. Felet kom av att XcodeGen kräver en Info.plist-sökväg i targetens `info`-objekt; enbart `properties` är inte giltig struktur i den använda versionen.
- Targeten pekar nu på den befintliga `VADER/Info.plist`, som innehåller `BGTaskSchedulerPermittedIdentifiers` och `UIBackgroundModes: fetch`.
- Berörda filer: `project.yml`. `VADER/Info.plist` fanns redan med rätt deklarationer och återanvänds.
- CI #765 (app delegate) och #764 (bakgrundsuppdatering) passerade på sina respektive commits. #760 stoppades av att testet kördes mot en mellanliggande commit före tillägget av `shouldDeliverImmediately`; den senare committen med hjälpfunktionen och testerna passerade separata körningar #761 och #762.
- Rättning av XcodeGen-strukturen kräver ny fullständig CI-körning. Ingen ny IPA verifierad och ingen fysisk iPhone-testning genomförd.


## Release-artefaktgranskning – saknade BGTask-nycklar i byggd Info.plist – 2026-11-22

- CI #768 på commit `9c55af2a` passerade XcodeGen, XCTest, iOS Release-build, unsigned IPA-paketering och artifact-upload.
- Direkt inspektion av den nedladdade IPA:n visade dock att den byggda `Payload/Regnvakt.app/Info.plist` saknade både `BGTaskSchedulerPermittedIdentifiers` och `UIBackgroundModes`, trots att deklarationerna fanns i källans `VADER/Info.plist`. Därför är artefakt #14752867522 inte godkänd för test av bakgrundsuppdatering.
- `project.yml` har nu både en giltig `info.path` och explicita `info.properties` för de två bakgrundsnycklarna. Detta ska säkerställa att XcodeGen skriver in dem i den genererade appens Info.plist.
- CI #769 på samma kodbas kunde inte starta XCTest eftersom GitHub-runnern saknade den begärda simulatorn `iPhone 16`; detta är ett runner-/destinationfel (exit 70), inte ett testassertionsfel. #768 körde däremot hela kedjan framgångsrikt före artefaktinspektionen.
- Ny CI krävs efter ändringen. Nästa IPA måste inspekteras på nytt och uttryckligen innehålla båda nycklarna innan den lämnas för fysisk testning.
- SHA-256 för granskad, ej godkänd IPA: `b63224c10bf7f7fe4cfa663f503b256a5c950a906e457b1c9fb8442143a527c6`. Ingen fysisk iPhone-testning eller merge.

## 2026-11-22 – Diagnostik för väderaviseringar

- **Problem:** Användaren bekräftade att testaviseringen levereras när appen ligger i bakgrunden, men skärmbild från Aviseringar visar noll kommande väderaviseringar och noll levererade.
- **Ändring:** `VADER/WeatherNotificationScheduler.swift` visar nu i schemaläggningsstatus antalet bevakade platser, färska prognoser, för gamla prognoser, identifierade riskhändelser och valda notiser. Detta skiljer frånvaro av riskhändelser från utgångna prognoser och urval som inte resulterar i schemalagda notiser.
- **Avsikt:** Diagnostik före ändring av risktrösklar eller prognoshorisont. Inga säkerhetsgränser eller notisfilter har ändrats.
- **Testning:** Kodändringen är committad på `feature/frost-notification-audit`. CI/build efter denna commit inväntas. Ingen fysisk iPhone-verifiering utförd.
- **Återstår:** Läs den nya statusraden i nästa IPA och använd räknarna för att identifiera varför notiskön är tom.

## 2026-11-22 – Korrigering av urvalet av första väderhändelse

- **Identifierad kodorsak:** Händelsebyggaren markerade den första timmen med en viss risktyp som använd, innan schemaläggaren kontrollerade om förvarningstidpunkten redan hade passerat eller låg inom tysta timmar. Om första regn-/snö-/vindhändelsen inte kunde schemaläggas förbrukades risktypen ändå, vilket gjorde att senare timmar med samma risktyp också försvann.
- **Ändring:** Händelsebyggaren kontrollerar nu schemaläggningsbar tidpunkt och tysta timmar innan den låser risktypen till dagens första händelse. Därmed kan en senare händelse av samma typ väljas om den första inte går att schemalägga. Säkerhetskritiska frost-/halkhändelser behåller omedelbar hantering och går förbi tysta timmar.
- **Avgränsning:** Inga risktrösklar, prognoshorisonter eller prioriteringsbudgetar ändrade.
- **Testning:** Kodgranskning genomförd mot makeEvents och makeRequests; automatisk CI/build efter commit inväntas. Ingen fysisk iPhone-verifiering.
- **Återstår:** Verifiera att senare händelser nu skapar väntande notiser och att diagnostikraden visar riskhändelser/valda/schemalagda antal i nästa IPA.

## 2026-11-22 – Testbar policy för vädernotiser

- Flyttade kontrollen för om en prognoshändelse får ta risktypens första-notisplats till den rena funktionen `WeatherWatchRules.canScheduleForecastEvent`.
- Schemaläggaren använder nu samma funktion innan den markerar risktypen som hanterad.
- Lade till fyra XCTest-fall: för kort framförhållning för rutinlarm, senare schemaläggbar händelse, tysta timmar för rutinlarm samt säkerhetskritisk omedelbar avisering under tysta timmar.
- Ändrade inte risktrösklar, horisont, budget eller notisbehörigheter.
- **Verifiering:** Kod och testfall är committade. XCTest/Release-build och IPA efter dessa ändringar är ännu inte verifierade. Ingen fysisk iPhone-testning.

## 2026-11-22 – Utökad gränstestning av notispolicy

- Lade till XCTest för exakt minsta framförhållningsgräns samt för rutinavisering utanför ett tystnadsfönster som passerar midnatt.
- Byggworkflowen i `.github/workflows/build.yml` triggas av push till `feature/frost-notification-audit`. Ny testcommit skickad för att starta den workflowen.
- **Verifiering:** Commit finns på utvecklingsgrenen. Workflow-resultat och XCTest är ännu inte bekräftade.

## 2026-11-22 – Robust simulatorval i CI

- Föregående dokumentation visar att CI #769 stoppade före XCTest eftersom den hårdkodade simulatorn `iPhone 16` saknades på GitHub-runnern.
- Byggworkflowen väljer nu en tillgänglig iPhone-simulator dynamiskt via `simctl list devices available --json` och skickar simulatorns UDID till `xcodebuild`.
- Ändringen är begränsad till testdestinationen; Release-bygget och IPA-paketeringen är oförändrade.
- Berörd fil i denna ändring: `.github/workflows/build.yml`.
- Verifiering: workflow-filen har lästs tillbaka från utvecklingsgrenen och den dynamiska destinationen finns på plats. Ingen ny CI-körning eller XCTest-resultat har kunnat bekräftas ännu; IPA är inte verifierad.

## 2026-11-22 – Validering av bakgrundsmetadata före IPA-paketering

- Byggworkflowen kontrollerar nu den faktiskt byggda appens `Info.plist` innan IPA skapas.
- Valideringen kräver exakt bundle identifier `app.walnut8211.vadra`, BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh` och `UIBackgroundModes`-värdet `fetch`.
- Om någon deklaration saknas avbryts paketeringssteget; en IPA med felaktig bakgrundskonfiguration kan därmed inte laddas upp som byggartefakt.
- Berörd fil: `.github/workflows/build.yml`.
- Verifiering: workflow-ändringen är committad. Python-valideringen körs först på GitHub-runnern mot den genererade appen; inget körresultat eller IPA är ännu verifierat.

## 2026-11-22 – SMHI-kontroll i bakgrundsuppdatering

- `WeatherViewModel.refreshMonitoredForecastsInBackground()` kontrollerar nu officiella SMHI-varningar före Open-Meteo-hämtningarna, så att varningarna prioriteras inom bakgrundsuppgiftens begränsade körtid.
- SMHI kontrolleras i en gemensam begäran mot samtliga uttryckligen bevakade koordinater; befintlig `beginCheck()`/generationskontroll används för att ogiltigförklara äldre svar.
- Kontroll av SMHI körs även om en eller flera Open-Meteo-hämtningar misslyckas, så länge bakgrundsuppgiften inte har avbrutits och det finns bevakade platser.
- Befintlig deduplicering, aktiv-varning-baseline, behörighetskontroll och åttaplatsereserv i `SMHIWarningService` återanvänds; ingen separat notifieringsväg har införts.
- Berörd fil: `VADER/WeatherService.swift`.
- **Verifiering:** Ändringen är committad och källkoden har lästs tillbaka. XCTest, CI, faktisk BGAppRefresh-körning och leverans på fysisk iPhone är ännu inte verifierade.

- Uppföljande prioritering: SMHI-kontrollen körs före de sekventiella Open-Meteo-hämtningarna eftersom iOS kan avbryta en bakgrundsuppgift när körtiden tar slut. Bevaknings-ID:n läses om innan SMHI-koordinaterna byggs och före varje prognos skrivs till schemaläggaren.
- Bakgrundsuppgiften avbryter återstående prognosarbete om `Task` har avbrutits. Detta minskar risken att en borttagen plats återinförs i prognosregistret.

## 2026-11-22 – Kör CI vid pull request

- Byggworkflowen körs nu även för pull requests riktade mot `feature/wind-radar`, vilket gör test- och Release-resultat synliga i PR-kontrollen och tillgängliga via PR-baserad CI-uppföljning.
- Push-triggern är begränsad till `main` för att undvika dubbla byggen för samma commit när utvecklingsgrenen redan ingår i en pull request.
- Berörd fil: `.github/workflows/build.yml`.
- **Verifiering:** Workflow-konfigurationen är committad och återläses i nästa kontroll. Själva GitHub Actions-körningen är ännu inte verifierad.

## 2026-11-22 – Teknisk målbild för serverbaserade SMHI-pushnotiser

- Skapade `docs/SERVER_PUSH_DESIGN.md` med föreslagen arkitektur för schemalagd SMHI-pollning, geografisk matchning, deduplicering, APNs, datamodell, integritet, säkerhet och felhantering.
- Supabase Edge Functions + Postgres beskrivs som ett förslag, inte som ett valt eller driftsatt backend-system. Inget nytt konto eller någon extern tjänst har skapats.
- Dokumentet skiljer på förberedelser före Apple Developer Program och implementation efter att APNs capability, nyckel och provisioning kan konfigureras.
- Serverpush ska komplettera befintliga lokala notiser. Klienten ska inte innehålla APNs-hemligheter eller backendens service-role-nyckel.
- **Berörda filer:** `docs/SERVER_PUSH_DESIGN.md`, `docs/DEVELOPMENT_LOG.md`.
- **Verifiering:** Dokumenten är committade och ska läsas tillbaka från grenen. Ingen backendkod, APNs-konfiguration eller pushleverans är implementerad eller testad.

## 2026-11-22 – CI-trigger verifiering och branchberoende

- Kontrollerade workflow-filen både i PR-grenen och i målgrenen `feature/wind-radar`.
- PR-grenens `.github/workflows/build.yml` innehåller `pull_request` mot `feature/wind-radar`, men GitHub använder workflow-definitionen från målgrenen för att starta en pull_request-körning. Målgrenens nuvarande workflow saknar `pull_request`-trigger.
- Därför kan PR-grenens ändring inte ensam aktivera den avsedda PR-körningen. Att lägga till triggern kräver en separat ändring i målgrenen eller en annan godkänd CI-väg.
- **Åtgärd:** Ingen ändring gjordes i `feature/wind-radar`; grenen lämnas orörd tills ändringen är godkänd/integrerad där.
- **Verifiering:** Läste båda versionerna av workflow-filen från GitHub. Ingen körning eller byggstatus kunde bekräftas via tillgängliga GitHub-resultat.


## 2026-11-22 – Korrekt resultat från SMHI-bakgrundskontroll

- `SMHIWarningService.checkAndNotify(at:generation:)` returnerar nu `Bool`: `true` när SMHI:s platsbaserade varningspayload har hämtats och behandlats, även om notiser är avstängda eller saknar behörighet. Den returnerar `false` vid avbruten/inaktuell kontroll eller fel i den primära SMHI-hämtningen.
- `WeatherViewModel.refreshMonitoredForecastsInBackground()` räknar nu en lyckad SMHI-kontroll som ett lyckat bakgrundsjobb även om Open-Meteo-prognosen för samtliga bevakade platser misslyckas. En misslyckad SMHI-kontroll räknas däremot inte som lyckad bara för att platslistan finns.
- Ändringen påverkar iOS:s rapportering via `BGTask.setTaskCompleted(success:)`; den gör inte iOS:s schemaläggning garanterad och ersätter inte serverbaserad APNs-push. Tvångsavslut av appen kan fortfarande stoppa bakgrundsuppdateringar.
- **Berörda filer:** `VADER/NotificationInboxView.swift`, `VADER/WeatherService.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** Kodvägarna har lästs tillbaka från GitHub och kontrollerats för Bool-returer samt variabelordning. XCTest, Xcode-build och fysisk iPhone-test är ännu inte körda/verifierade i denna arbetsomgång.
- **Kvarstående:** Kör CI/build när PR-triggern kan aktiveras från målgrenen eller via godkänd alternativ väg. Verifiera sedan bakgrundskörning med SMHI lyckad/Open-Meteo misslyckad, båda lyckade, samt SMHI-fel. Kontrollera också att användarens inställningar för SMHI-notiser inte påverkar rapporteringen av en lyckad datahämtning.


## 2026-11-22 – Begränsa SMHI-anrop i bakgrundsuppdatering

- Den platsbaserade SMHI-kontrollen och den nationella översikten använde samma endpoint men gjorde två separata nätverksanrop i följd. I ett begränsat `BGAppRefreshTask` kunde det andra anropet förbruka tid som behövs för de uttryckligen bevakade platserna.
- `SMHIWarningService.checkAndNotify` har fått parametern `refreshNationwideOverview`, med standardvärdet `true` för befintliga anropsvägar. Bakgrundsuppdateringen skickar uttryckligen `false` och gör därmed endast den platsbaserade hämtningen. Övriga anropsvägar behåller uppdateringen av nationell översikt.
- Detta minskar en redundant endpoint-hämtning i bakgrunden; det garanterar inte att iOS kör bakgrundsjobbet eller att nätverket svarar inom en viss tid.
- **Berörda filer:** `VADER/NotificationInboxView.swift`, `VADER/WeatherService.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Verifiering:** Kodvägar och standardparameter har lästs tillbaka från GitHub. Ingen XCTest, Xcode-kompilering eller fysisk enhetstest har körts i denna arbetsomgång.
- **Kvarstående:** Kontrollera att alla anrop använder standardvärdet där nationell översikt ska uppdateras; verifiera i CI att signaturändringen kompilerar och att bakgrundsflödet fortfarande schemalägger lokala SMHI-notiser.


## 2026-11-22 – Stabil SMHI-identitet vid ändrad varningsnivå eller rubrik

- Granskningen av notislivscykeln hittade en inkonsekvens: notis-ID och schemaläggningsanspråk använde varningsområdets identitet plus starttid, men aktiv-baslinjen använde även nivå och rubrik.
- Om SMHI ändrade exempelvis gul till orange eller uppdaterade formuleringen kunde samma pågående varning därför räknas som en ny händelse och skapa en extra notis.
- Aktiv-baslinjen använder nu samma stabila händelsefingeravtryck som notis-ID:t. En varning som upphör tas fortfarande bort ur baslinjen och kan notifieras på nytt om den senare återkommer som en ny aktiv episod.
- **Berörda filer:** `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Test:** Ett XCTest har lagts till för att verifiera att samma varningsområdesidentitet och starttid inte blir en ny händelse vid ändrad presentation. Testet är tillagt men ännu inte kört i Xcode/CI.
- **Migreringsnotering:** Äldre sparade baslinjer med formatet nivå/rubrik/start matchar inte det nya fingeravtrycket. En redan aktiv varning kan därför i vissa installationer ge en engångsnotis efter uppdateringen; därefter används stabil identitet.
- **Status:** Kod och test är committade på `feature/frost-notification-audit`. Ingen merge, IPA eller fysisk iPhone-verifiering.


## 2026-11-22 – Stabiliserad upptäckt av nya nationella SMHI-varningar

- Uppföljande granskning hittade samma identitetsproblem i den nationella varningsöversikten: nya varningar jämfördes med en signatur som innehöll nivå och rubrik.
- När SMHI uppdaterade nivå eller formulering kunde en redan känd nationell varning därför markeras som ny igen och aktivera indikatorn för nya nationella varningar.
- Nationell jämförelse använder nu samma stabila fingeravtryck (varningsområdets ID + starttid) som lokal SMHI-notisschemaläggning.
- Uppdaterade även en missvisande kodkommentar om hur notis-ID hanterar rubrikändringar.
- **Berörd fil:** `VADER/NotificationInboxView.swift`.
- **Verifiering:** Ändringen har lästs tillbaka och strukturellt kontrollerats. Befintliga XCTest täcker stabilt fingeravtryck, men XCTest/CI/build är ännu inte körda efter denna commit.
- **Status:** Committad på `feature/frost-notification-audit`; ingen merge, IPA eller fysisk iPhone-verifiering.

## 2026-11-22 – Tydligare status för SMHI-varningar och aviseringshistorik

- SMHI-korten i aviseringsvyn visar nu uttryckligen om varningen är **AKTIV VARNING** eller **KOMMANDE VARNING**, baserat på varningens starttid.
- Sektionen med redan levererade iOS-notiser har bytt rubrik till **HISTORIK – LEVERERADE AVISERINGAR** och förklarar att en levererad notis inte innebär att SMHI-varningen fortfarande är aktiv.
- Historiken rensas inte automatiskt. Användaren behåller kontrollen via befintliga funktioner för att radera en notis eller rensa historiken.
- **Berörda filer:** `VADER/NotificationInboxView.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Verifiering:** Källändringen är committad och ska läsas tillbaka. Ingen XCTest eller Xcode-kompilering har körts i denna arbetsomgång; UI måste verifieras i en byggd app på iPhone.


## 2026-11-23 – Säker migrering av nationell SMHI-baslinje

- Åtgärdade en övergångsrisk efter ändringen från äldre nationella signaturer (`id|nivå|rubrik`) till stabila händelsefingeravtryck (`smhi|id|starttid`). Utan migrering kunde alla redan kända nationella varningar felaktigt markeras som nya efter uppdatering.
- Vid första kontrollen efter uppdatering identifieras en äldre baslinje och jämförs mot aktuella varningar i det gamla formatet. Därefter sparas den nya stabila baslinjen. Verkligt nytillkomna varningar upptäcks fortfarande under migreringen.
- Första kontrollen utan tidigare baslinje etablerar endast baslinje och markerar inte allt som nytt.
- **Berörda filer:** `VADER/SMHIWarningNotificationPolicy.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** Fyra XCTest-fall tillagda för migrering, ny varning under migrering, första baslinje och stabil efterföljande baslinje. Körs i nästa CI efter commit.
- **Status:** Ändringen görs isolerat på `feature/frost-notification-audit`. Ingen merge eller produktionsändring.

## 2026-11-23 – CI-verifiering och städning av byggvarning

- Senaste PR-körningen för commit `fa8ff764dab67ff721ebce5b8b042a59c3dc95b8` slutfördes med `success`.
- XCTest körde 78 tester med 0 fel. De fyra nya testerna för nationell SMHI-baslinjemigrering passerade.
- iOS Release-enhetsbygge och paketering av osignerad IPA lyckades. Artifact: `Regnvakt-unsigned-IPA`, GitHub Actions run `45128499660`.
- CI-loggen visade en Swift-varning eftersom returvärdet från bakgrundsuppdateringen ignorerades. Anropet i `VADER/NotificationInboxView.swift` uttrycker nu avsiktligt ignorerat resultat med `_ = await`.
- **Berörda filer:** `VADER/NotificationInboxView.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Verifiering:** Föregående commit är byggd och testad; varningsstädningen är en separat efterföljande kodändring och inväntar ny CI-körning. Ingen fysisk iPhone-verifiering.
- **IPA:** Den tidigare byggda IPA:n motsvarar commit `fa8ff764`, inte den nya varningsstädningen. Ny IPA ska byggas från den nya committen innan den betraktas som senaste.
- **Kvarstående:** Kontrollera ny CI, därefter fortsätta med fysisk testning av notiser och bevakade platser. Ingen merge eller ändring av målgrenen.

## 2026-11-23 – Slutlig CI-verifiering och ny IPA

- PR #1:s senaste körning, GitHub Actions run [45138474956](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/45138474956), slutfördes med `success` på PR-head `d83d91b19d1d8efbe4e19ad19a7e091994d41082`.
- Föregående kodkörning [45138441840](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/45138441840) passerade också. Den innehåller ändringen som uttryckligen ignorerar Bool-returen från den publika enkoordinats-wrappern.
- XCTest: 78 tester körda, 0 fel. `TEST SUCCEEDED`.
- iOS Release-enhetsbygge: `BUILD SUCCEEDED`.
- Den byggda appens Info.plist validerades för bundle ID `app.walnut8211.vadra`, BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh` och bakgrundsläget `fetch`.
- Osignerad IPA paketerades och laddades upp som artifact `Regnvakt-unsigned-IPA`, artifact ID `14802545926`, från PR-head `d83d91b...`. Artefakten har kontrollerats som ZIP/IPA och innehållet passerade ZIP-integritetstest.
- **Berörda filer i kodändringen:** `VADER/NotificationInboxView.swift`. Denna uppföljning uppdaterar endast denna logg.
- **Varningar:** Xcode rapporterade att AppIntents-metadataextraktion hoppades över eftersom appen inte använder AppIntents.framework. Det är en informationsvarning och bygget passerade. Den tidigare Swift-varningen om ignorerat SMHI-returvärde är inte längre ett stoppande problem.
- **Begränsning:** IPA:n är osignerad. Ingen fysisk iPhone-installation eller bakgrundsnotisleverans är verifierad. iOS BGAppRefresh är best-effort; stabil leverans när appen är tvångsavslutad kräver fortsatt serverbaserad APNs-lösning.
- **Git:** `feature/frost-notification-audit`; dokumentationsuppdateringen görs som separat commit. PR #1 är fortsatt draft/open mot `feature/wind-radar`; ingen merge eller ändring av målgrenen.
- **Nästa steg:** Fortsätt granska livscykeln för flera bevakade platser och borttagna platser. Verifiera därefter den osignerade IPA:n på fysisk iPhone via användarens sideload-flöde.

## 2026-11-23 – Avgränsning av kustnära SMHI-träffområde

- Granskningen av geografisk matchning visade att namnet `Vänern` klassificerades som marint och därmed fick samma 75 km närhetsradie som kust- och havsdistrikt.
- Vänern är en insjö och ska inte omfattas av kustnära fångstområde. Det kan annars ge falska lokala träffar långt från sjön.
- Klassificeringen har flyttats till den testbara policyn `SMHIWarningNotificationPolicy.isMarineWarningArea(areaCode:areaName:)`. Den officiella GeoJSON-koden `SWE_SEA_DISTRICTS` prioriteras; namnreservlistan omfattar havs-/kustdistrikt men inte Vänern.
- **Berörda filer:** `VADER/SMHIWarningNotificationPolicy.swift`, `VADER/NotificationInboxView.swift`, `Tests/SMHIWarningNotificationPolicyTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** Fem påståenden tillagda i ett XCTest för havskod, Skagerrak, Bottenhavet, Vänern och Hudiksvall. Ändringen är ännu inte körd i CI; resultat inväntas.
- **Risk/avgränsning:** Detta ändrar endast klassificeringen som styr 75 km respektive 5 km närhetsradie. Polygoninnehåll och SMHI:s officiella varningsgeometri ändras inte.
- **Git:** `feature/frost-notification-audit`; ingen merge eller ändring av målgrenen.
- **Kvarstår:** Verifiera XCTest, Release-build och IPA i CI. Geografisk träffsäkerhet måste även kontrolleras mot verkliga SMHI-varningspolygoner och platser nära kust/insjö.


## 2026-11-23 – Verifierad geografisk korrigering och IPA 820

- GitHub Actions PR-körning #820 ([45163378558](https://github.com/72cbbw422f-alt/project-orbit/actions/runs/45163378558)) kördes på aktuell kodcommit `bb7217dc329c7a321998ea2e2c0227bdc9354f92` och slutfördes med `success`.
- XCTest: 79 tester körda, 0 fel. `TEST SUCCEEDED`. De nya testerna för marin klassificering och undantaget Vänern ingår.
- iOS Release-enhetsbygge: `BUILD SUCCEEDED`.
- Workflowens metadata-validering passerade; bundle ID är `app.walnut8211.vadra`, BGTaskScheduler-ID är `app.walnut8211.vadra.weather-refresh` och bakgrundsläget `fetch` finns.
- Osignerad IPA paketerades och laddades upp: artifact `Regnvakt-unsigned-IPA`, ID `14814955452`, från commit `bb7217d...`. Arkivet och den inre IPA-filen har kontrollerats med ZIP-integritetstest.
- Xcode visar en informationsvarning om att AppIntents-metadataextraktion hoppas över eftersom AppIntents.framework inte används. Detta stoppade inte bygget.
- **Begränsning:** IPA:n är osignerad. Ingen fysisk iPhone-installation, SMHI-polygonvalidering mot aktuella verkliga varningsdata eller bakgrundsleverans efter tvångsavslut är verifierad.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge eller ändring av målgrenen.


## 2026-11-23 – Rotorsaksanalys: SMHI-notiser kräver appöppning

- Användartestet bekräftar att SMHI-notiser fortfarande i praktiken upptäcks/visas först när Regnvakt öppnas. Detta är fortsatt ett öppet produktfel, inte verifierat löst.
- Kodgranskningen bekräftar följande kedja:
  1. BGAppRefreshTask registreras med identifieraren app.walnut8211.vadra.weather-refresh.
  2. Nästa körning begärs tidigast efter 30 minuter, men iOS bestämmer om och när uppgiften faktiskt körs.
  3. Bakgrundsjobbet hämtar SMHI-data för sparade, uttryckligen bevakade platser och skapar därefter en lokal notis när en ny aktiv varning upptäcks.
  4. Den lokala SMHI-notisen har en kort tidsutlösare efter upptäckt. Den kan inte upptäcka en varning på egen hand när appen inte körs.
- Detta förklarar symptomets timing: om iOS inte ger appen bakgrundstid sker SMHI-hämtningen först vid nästa appöppning. Att ändra den lokala notisens tidsutlösare löser inte detektionsproblemet.
- **Slutsats:** Tillförlitlig upptäckt oberoende av appens bakgrundskörning kräver en server som hämtar SMHI-data och skickar APNs-push. APNs är ännu inte konfigurerat och kräver Apple Developer Program, Push Notifications capability, provisioning/entitlements och APNs-nyckel. Ingen pushfunktion får beskrivas som aktiv innan den är driftsatt och testad.
- **Beslut som krävs före backend:** bekräfta Supabase eller annan driftplattform samt godkänna ägande, region, kostnad och lagring av bevakade platskoordinater. Inga konton eller externa resurser skapas utan detta beslut.
- **Berörda filer i denna arbetsomgång:** endast denna logg. Ingen produktionskod ändrad.
- **Tester/verifiering:** statisk granskning av VADER/VADERApp.swift, VADER/WeatherService.swift, VADER/NotificationInboxView.swift, VADER/SMHIWarningNotificationPolicy.swift och docs/SERVER_PUSH_DESIGN.md. Inget nytt XCTest eller fysisk enhetstest utfört.
- **Git/CI vid dokumentationstillfället:** feature/frost-notification-audit, PR #1 fortsatt draft/open mot feature/wind-radar, head 10ef6af1da747892773e5691b439f1cbd827524a. CI #821 var fortfarande in_progress; senaste fullt verifierade appbuild är #820 med 79 XCTest utan fel, Release-build och osignerad IPA.
- **Kvarstår:** invänta CI #821; fatta backendbeslut; därefter implementera och verifiera APNs i separata steg när Apple-beroendena finns. Fortsatt lokal bakgrundsnotis kan endast betraktas som best-effort.


## 2026-11-23 – Prioritera vanliga vädervakter i bakgrundsuppdatering

- Användarbeslut: fokusera på lokala notiser för vanliga vädervakter (frost, regn, snö, vind och åska). Server/APNs för SMHI avvaktas.
- Kodgranskningen visade att `refreshMonitoredForecastsInBackground()` hämtade och analyserade SMHI-varningar **före** Open-Meteo-prognoserna. iOS ger BGAppRefresh en begränsad och opportunistisk körtid; SMHI-arbetet kunde därmed förbruka tid som behövs för att uppdatera de vanliga vädervakterna.
- Bakgrundsuppgiften är nu avgränsad till uttryckligen bevakade platser och Open-Meteo-prognoser. SMHI-kontrollen i just denna bakgrundsväg är borttagen. Befintlig SMHI-kontroll i förgrundsflödet lämnas orörd.
- Resultatet från bakgrundsuppgiften baseras nu på om minst en vanlig prognos uppdaterades.
- **Berörd kodfil:** `VADER/WeatherService.swift`.
- **Tester:** Ingen lokal Xcode-miljö tillgänglig i denna arbetsomgång. CI körs automatiskt efter commit; XCTest/Release-resultat redovisas när workflowen slutförts.
- **Enhetstest:** Inte utfört. Ingen fysisk iPhone-verifiering av bakgrundsleverans.
- **Begränsning:** BGAppRefresh är fortsatt best-effort. Denna ändring ger vanliga vädervakter företräde om iOS startar uppgiften, men garanterar inte att iOS startar den.
- **Git:** `feature/frost-notification-audit`; PR #1 förblir draft/open mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Nästa steg:** Verifiera CI, granska schemaläggning och uppdateringsflöde för lokala vädernotiser, samt kontrollera pending-notiser och borttagna/avstängda platser.


## 2026-11-23 – Granskning av schemaläggning för vanliga vädervakter

- Fortsatt kodgranskning av `WeatherNotificationScheduler`, `WeatherNotificationBudget`, `WeatherWatchRules`, `NotificationSettingsView`, `VaktView` och relevanta delar av `WeatherService`.
- Bekräftat i koden:
  - Regn, snö, vind och åska skapar högst en första schemaläggningsbar händelse per risktyp och bevakad plats inom den åtta timmar långa notishorisonten.
  - Frost och halkrisk behandlas som säkerhetskritiska och kan schemaläggas direkt när den ordinarie förvarningstiden redan passerat.
  - Tysta timmar gäller vanliga prognosnotiser men inte frost/halkrisk.
  - Ändringar av vädervakternas reglage, förvarningstid och tysta timmar startar en ny global avstämning av väntande notiser.
  - Den globala avstämningen räknar in andra appars och SMHI:s väntande notiser i sin konservativa kapacitetsbudget, och bevarar redan väntande omedelbara frostnotiser.
  - Avstängda/borttagna platser tas bort ur prognosregistret och deras väntande samt levererade prognosnotiser rensas innan återstående platser stäms av igen.
- Medvetet beteende: vid appstart används endast prognoser som är högst två timmar gamla. Äldre prognoser ger inga nya notiser och deras gamla väntande vädernotiser rensas för att undvika att skicka aviseringar baserade på inaktuellt väder.
- Inga ytterligare kodändringar gjordes i denna granskningsomgång; ingen ny testkod tillagd. Detta är en statisk kodgranskning, inte ett bevis på leverans på fysisk iPhone.
- **CI:** GitHub Actions #823 kör fortfarande på commit `78094eec0fff376a2ad1cec75a8c7eda61bcc0d2`. Xcode-projektgenerering är klar; steget att välja simulator är fortfarande igång, så XCTest, Release-build och IPA är ännu inte verifierade för denna commit.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Nästa steg:** få CI #823 i mål och därefter åtgärda eventuella verifierade fel. Fortsätt sedan med riktade tester av schemaläggningsregler och fysisk iPhone-testning av vanliga vädernotiser.


## 2026-11-23 – Riktade tester för vädernotisernas tidsgränser

- Lade till XCTest för förvarningstid för vanliga prognosnotiser, omedelbar schemaläggning av säkerhetskritiska händelser när förvarningstiden passerat, undantag från tysta timmar för säkerhetskritiska händelser samt 30-sekunders marginalen före schemaläggning.
- Testerna ligger i `Tests/FrostRiskRulesTests.swift` och testar den rena regelmodulen `WeatherWatchRules`; de verifierar inte iOS leverans eller schemaläggning i en fysisk enhet.
- **Berörda filer:** `Tests/FrostRiskRulesTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** nya XCTest är tillagda men inväntar GitHub Actions. Ingen lokal Xcode-körning eller fysisk iPhone-testning i denna arbetsomgång.
- **CI före ändringen:** #824 lyckades på tidigare head `4396b5bf63877b48a109afb6efb535b13c9cc927`, inklusive XCTest, Release-bygge och IPA-paketering.
- **Git:** `feature/frost-notification-audit`; teständringen är commit `77c41d088f227809639b274301c4f0528da78fe0`. PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** verifiera att de nya testerna passerar i CI. Därefter fortsätter testtäckningen för stabila notis-ID:n och sommartids-/vintertidsövergångar. Fysisk leverans på iPhone är fortfarande ej verifierad.


## 2026-11-23 – Sommartidsgranskning och förvaringsgränser

- Utökade `Tests/FrostRiskRulesTests.swift` med test för den svenska höstens dubbla 02:30-timme vid övergången från sommartid till normaltid.
- Lade även till test för att negativ förvarningstid normaliseras till noll och att 30-sekunders säkerhetsmarginalen fortfarande respekteras.
- **Berörda filer:** `Tests/FrostRiskRulesTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** CI #825 och #826 kör fortfarande mot tidigare commits. Den nya teständringen är commit `6c7bd38789d251518b342ac0d1007a8736156680`; CI för denna ändring inväntas. Ingen lokal Xcode-körning.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** invänta CI för samtliga teständringar, kontrollera stabila ID:n för upprepade prognosuppdateringar och genomföra fysisk notisverifiering på iPhone.


## 2026-11-23 – Unika prognosnotiser vid höstens tidsomställning

- Granskningen hittade en identitetskollision: vanliga prognosnotiser använde svensk lokal timme (yyyyMMddHH). Under höstens återgång från sommartid förekommer exempelvis 02:00 två gånger med olika UTC-offset, men samma notis-ID. Den senare prognostimmen kunde därför ersätta den tidigare.
- WeatherWatchRules.forecastHourIdentifier(for:) skapar nu identiteten med datum, timme, minut och UTC-offset (yyyyMMddHHmmXXX). Det skiljer de två verkliga 02:30-tillfällena åt och behåller stabil identitet vid upprepade hämtningar av samma timprognos.
- WeatherNotificationScheduler.swift använder den gemensamma funktionen för regn, snö, vind, åska och halkrisk. Frost behåller avsiktligt sin dagsbaserade identitet.
- **Tester:** nytt XCTest verifierar att de två 02:30-tillfällena får olika ID och att samma prognostid ger stabil identitet. CI inväntas; ingen lokal Xcode-körning eller fysisk iPhone-testning.
- **Berörda filer:** VADER/WeatherWatchRules.swift, VADER/WeatherNotificationScheduler.swift, Tests/FrostRiskRulesTests.swift, docs/DEVELOPMENT_LOG.md.
- **Git:** feature/frost-notification-audit; PR #1 är fortsatt draft/open mot feature/wind-radar. Ingen merge.
- **Kvarstår:** verifiera CI för senaste kod och dokumentation, kontrollera att prognoskällans tim-ID:n hanteras korrekt runt tidsomställningen och testa verklig leverans på iPhone.


## 2026-11-23 – Absoluta tidsstämplar i prognospipelinen

- Open-Meteo hämtas nu med `timeformat=unixtime`. Timprognoser lagras med absoluta Unix-tidsstämplar i sina ID:n, så höstens dubbla lokala timme får två olika verkliga tidpunkter.
- Dygnsdatum, soluppgång och solnedgång konverteras separat med API:ets tidszon och `utc_offset_seconds`. Soltider och dagslängd beräknas från absoluta tidpunkter.
- Lade till `HourForecast.date`, som hanterar nya absoluta ID:n och fortsätter läsa äldre cachade lokala tidssträngar. Äldre cachedata kan inte återställa den redan förlorade skillnaden mellan höstens två upprepade timmar.
- Riskbedömning, startsidans väderhändelse, vaktsidan, dygnsdetaljer och notisschemaläggning använder nu den gemensamma datumegenskapen i stället för egna lokala strängparsningar.
- **Berörda filer:** `VADER/WeatherService.swift`, `VADER/WeatherModels.swift`, `VADER/ContentView.swift`, `VADER/VaktView.swift`, `VADER/WeatherNotificationScheduler.swift`, `Tests/FrostRiskRulesTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** lagt till parser-tester för båda 02:30-förekomsterna hösten 2026 samt bakåtkompatibilitet för äldre cache-ID. CI inväntas; ingen lokal Xcode-miljö eller fysisk iPhone-testning.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** granska API:ets Unix-konvention mot verkliga svar, verifiera CI-kompilering och XCTest, kontrollera UI-sortering/dygnsgruppering och därefter skapa IPA från godkänd CI-körning.

- **CI-fel rättat 2026-11-23:** De första tre körningarna stoppades av felaktigt escapade Swift-stränginterpoleringar i de nya DST-testerna. Testkoden är korrigerad genom att först skapa datumobjekten och därefter bygga ID-strängarna. Ny CI-körning inväntas.


## 2026-11-23 – Rätta testmålets modellberoende efter CI-fel

- CI #838 visade att DST-testerna inte kunde kompilera eftersom `HourForecast` inte ingick i VADERTests mål. Modellen ligger i `VADER/WeatherModels.swift`, som hittills endast kompilerades i appmålet.
- Lade till `WeatherModels.swift` som källfil i testmålet. Filen innehåller de vädermodeller som testet behöver; appmålets egen kompilering påverkas inte.
- Korrigerade samtidigt dubbla backslash i stränginterpoleringen i Unix-tidsstämpeltesterna.
- **Berörda filer:** `project.yml`, `Tests/FrostRiskRulesTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** CI #838 misslyckades vid testkompilering (`HourForecast` saknades i testmålet). CI #839 körde på den efterföljande dokumentationscommiten och verifierar inte dessa ändringar. Ny CI körs efter ändringarna; XCTest, Release-bygge och IPA inväntas.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt draft/open mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** verifiera att modellfilen kan kompileras i testmålet utan symbolkonflikter, kontrollera DST-testerna, därefter granska Open-Meteo Unix-tidskonvention och generera IPA först efter grön CI.


## 2026-11-23 – Återställ deduplicering efter levererad aktuell frostrisk

- Granskningen hittade en skillnad mellan den äldre per-plats-schemaläggaren och den globala avstämningen: den äldre vägen läste levererade omedelbara frostmärkningar och sparade dagens datum per plats, men den globala vägen gjorde inte det.
- Det kunde göra att en redan levererad aktuell frostrisk glömdes efter att global avstämning tagit över, så en senare prognosuppdatering samma svenska kalenderdag kunde skapa ytterligare en frostavisering.
- Den globala avstämningen synkroniserar nu senaste levererade omedelbara frostdag per fortfarande registrerad plats innan nya prognoshändelser skapas. Endast Regnvakt-frostnotiser med rätt plats-ID, watch=frost, immediate=true och giltigt alertDay räknas.
- **Berörda filer:** VADER/WeatherNotificationBudget.swift, VADER/WeatherNotificationScheduler.swift, Tests/WeatherNotificationBudgetTests.swift, docs/DEVELOPMENT_LOG.md.
- **Tester:** två nya XCTest täcker återställning av senaste datum, ignorering av borttagna platser/SMHI/icke-omedelbara aviseringar samt saknat datum. CI inväntas; ingen lokal Xcode-körning eller fysisk iPhone-testning.
- **Git:** feature/frost-notification-audit; PR #1 fortsatt draft/open mot feature/wind-radar. Ingen merge.
- **Kvarstår:** verifiera XCTest och Release/IPA i CI, därefter fortsätta granskningen av notisernas livscykel och fysisk leverans på iPhone.


## 2026-11-28 – Rätta generisk typinferens i notisschemaläggaren

- CI #1048 stoppades i Swift-kompileringen av `VADER/WeatherNotificationScheduler.swift`. Xcode rapporterade sex förekomster av `Generic parameter 'Value' could not be inferred` vid avkodning av det lagrade prognosregistret.
- Samtliga sex anrop till `WeatherWatchRules.decodeForecastRegistry` anger nu den konkreta typen `StoredForecast` explicit. Ändringen påverkar endast typinferensen; registerformat, lagring och schemaläggningsbeteende är oförändrade.
- **Berörd kodfil:** `VADER/WeatherNotificationScheduler.swift`.
- **Dokumentation:** `docs/DEVELOPMENT_LOG.md`.
- **Tester/CI:** CI #1048 misslyckades före testkörningens genomförande; appbygge och IPA-paketering hoppades över. Efter rättningen är en ny CI-körning ännu inte synlig. Ingen lokal Xcode-körning eller fysisk iPhone-testning.
- **Git:** `feature/frost-notification-audit`; kodrättning commit `e82cdf7eef49f4cf145f40fdfbda93bbaa74bbeb`. PR #1 är fortsatt öppen som Draft mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** invänta ny CI, granska eventuella återstående kompilerings-/testfel och skapa IPA först när hela verifieringskedjan passerar.


## 2026-11-28 – Korrigera Swift-inferensrättningen efter CI #1049/#1050

- CI #1049 och #1050 bekräftade att den första rättningen med explicit generisk specialisering inte löste kompileringen: samtliga sex anrop gav fortfarande `generic parameter 'Value' could not be inferred` i `WeatherNotificationScheduler.swift`.
- Rättningen har ändrats till sex lokalt typade mellanvariabler av typen `[String: StoredForecast]?`. Den generiska avkodningsfunktionen får därmed sin returtyp via kontextuell typning i stället för explicit generisk specialisering.
- **Berörd kodfil:** `VADER/WeatherNotificationScheduler.swift`.
- **Tester/CI:** #1049 och #1050 misslyckades under kompileringen före XCTest; iOS-bygge och IPA-paketering hoppades över. Den nya typningsändringen är commit `3eb45565fb409123e578b6826b08304d3dd4d7c1`; CI-resultat inväntas.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt öppen som Draft mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** verifiera att de sex anropen kompilerar, därefter XCTest, iOS Release-bygge och IPA. Fysisk iPhone-notisleverans är fortfarande ej verifierad.


## 2026-11-28 – CI #1051/#1052 godkända och unsigned IPA publicerad

- **CI #1051** på kodcommit `3eb45565fb409123e578b6826b08304d3dd4d7c1`: samtliga steg godkända, inklusive Xcode-projektgenerering, frosttester, iOS-enhetsbygge, IPA-paketering och artifact-uppladdning.
- XCTest: **112 tester, 0 fel**. `WeatherNotificationBudgetTests`: 63 tester, 0 fel. `WeatherWatchRulesTests`: 14 tester, 0 fel. Övriga tester ingår i totalsumman.
- Release-bygget rapporterade `BUILD SUCCEEDED`. IPA skapades som `VADER-unsigned.ipa` och laddades upp som GitHub Actions-artifact `Regnvakt-unsigned-IPA`, artifact-ID `15284478186`, storlek 4 986 079 byte. Artifactens giltighetstid går ut 2026-12-12 22:49 UTC. SHA-256 för artifact-arkivet: `fe2da106f9c041b7a6a28ab6518938c60a44cfeedec1780db398e2e409b5bd90`.
- **CI #1052** på dokumentationscommit `57000d444699ea7d435e5b23908b1eca4e4cd68b`: samtliga bygg- och teststeg godkända.
- **Viktigt:** IPA är osignerad. Den är byggverifierad och paketerad men inte signerad eller installerad på fysisk iPhone. Pushnotiser i bakgrund/avslutad app är därför ännu inte verifierade i verklig enhetstestning.
- **Git:** gren `feature/frost-notification-audit`; PR #1 är fortsatt öppen som Draft mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Kvarstår:** granska PR-diffen och basgrenens avsikt, därefter planera fysisk iPhone-verifiering av notisleverans, öppning via notis till rätt bevakad plats, deduplicering, borttagning av platser samt att SMHI-notiser lämnas orörda. Ingen funktion betraktas som produktionsverifierad enbart på grund av CI.




## 2026-11-28 – CI-verifiering av notisroutning och IPA

- **CI #1055** (run `46198889427`) på kodcommit `2510d383a8f6469c00ec47b6ab483f17954c3e32` slutfördes med `success`. Alla steg passerade: Xcode-projektgenerering, frost-/notistester, iOS-enhetsbygge, paketering av osignerad IPA och artifact-uppladdning.
- De fyra nya koordinatparser-testerna ingår i denna körning. Teststeget är grönt; CI-jobbet rapporterar inte i det sammanfattade stegsvaret något separat totalantal för XCTest.
- Artifact `Regnvakt-unsigned-IPA`, ID `15285288528`, skapades från exakt kodcommit `2510d383a8f6469c00ec47b6ab483f17954c3e32`. Arkivstorlek 4 985 938 byte; SHA-256 `f59e7040ba94fb7e3120ee66b3e1ccf6d933101ef567e61df4f8d04571e49a85`. Giltigt till 2026-12-12 23:11 UTC.
- Artifacten har hämtats och kontrollerats: ZIP innehåller `VADER-unsigned.ipa`; IPA-arkivet innehåller `Payload/Regnvakt.app`. Bundle ID `app.walnut8211.vadra`, version `1.0.1055`, build `1055.1`. Ingen `embedded.mobileprovision` eller kodsignatur finns; IPA är avsiktligt osignerad.
- **CI #1056** (run `46198916621`) på dokumentationscommit `d71a315c72e16ff7cc8d51b71278c08076db1d6b` slutfördes också med `success`, inklusive XCTest, iOS-bygge, IPA-paketering och artifact-uppladdning.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Kvarstår:** fysisk iPhone-testning av notisleverans när appen ligger i bakgrunden/är avslutad samt notisklick och kallstart till rätt plats. CI bekräftar inte APNs-/iOS-bakgrundsleverans. IPA måste signeras/provisioneras med en kompatibel metod innan installation. Kontrollera även att borttagna platser och SMHI-notiser påverkas korrekt i verklig användning.


## 2026-11-29 – Validera notisens destination innan kallstartsöverlämning

- Fortsatt granskning av notisklickflödet visade att `RegnvaktNotificationDelegate` tidigare sparade varje payload som innehöll strängarna `locationID` och `place` utan att validera dem förrän vädertjänsten försökte öppna platsen. Ogiltig data kunde därför skrivas till den beständiga väntande routen.
- `WeatherWatchRules.notificationRoute(fromUserInfo:)` validerar nu hela destinationsparet innan lagring: koordinat-ID måste kunna parsas inom giltiga latitud-/longitudintervall och ortsnamnet får inte vara tomt eller enbart blanksteg. `WeatherService` behåller sin separata koordinatvalidering vid användning.
- `RegnvaktNotificationDelegate` använder den gemensamma valideraren och sparar/publicerar endast en giltig route. Normal giltig payload och befintligt kallstartsbeteende är oförändrade.
- Två nya XCTest täcker giltig route samt saknade fält, ogiltiga koordinater och tomt ortsnamn.
- **Berörda filer:** `VADER/WeatherWatchRules.swift`, `VADER/VADERApp.swift`, `Tests/WeatherNotificationBudgetTests.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Commits:** regel/helper `bb12a7b64a9401d0aefead5a6b9f0e1af40d8b39`; delegate `f9385d6b2715480c5fcd33ed467c313da60d79bb`; test `d0a4801aeff1150f5cb5ac02b37516a197f3d7e9` och korrigerat blankstegstest `de4a1d8ca923650c8ff8e6eaf6cdcbb905369a5d`.
- **Tester/CI:** XCTest är tillagda men ännu inte körda i CI. Ingen lokal Xcode-miljö eller fysisk iPhone-testning.
- **Kvarstår:** invänta CI för den nya payloadvalideringen; därefter fortsätta verifiera verkligt notisklick och leverans på iPhone. PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.


## 2026-11-29 – CI #1060 godkänd och IPA verifierad

- **CI #1060** (run `46201479708`) slutfördes med `success` på kodcommit `de4a1d8ca923650c8ff8e6eaf6cdcbb905369a5d`.
- Samtliga steg passerade: XcodeGen, appikon, projektgenerering, simulatorval, frost-/notis-XCTest, iOS device Release-build, IPA-paketering och artifact-uppladdning.
- Artifact `Regnvakt-unsigned-IPA`, ID `15286086703`, storlek 4 985 441 byte, SHA-256 `3e23f3c8ffab91b12b011330e82c33417b9180e0418e430cf4c58dcfcfe857c1`. Giltig till 2026-12-12 23:40:22 UTC.
- Artifacten hämtades och verifierades. ZIP innehåller `VADER-unsigned.ipa`; IPA innehåller `Payload/Regnvakt.app`. IPA SHA-256: `0a9f66a6f12f774046ca2559568b6ce58b4a78c84a96443976a628bc8d8cc438`.
- Metadata: bundle ID `app.walnut8211.vadra`, version `1.0.1060`, build `1060.1`. Ingen `embedded.mobileprovision` eller `_CodeSignature` finns; artefakten är avsiktligt osignerad.
- Separat verifieringsrapport finns i `docs/CI-1060-VERIFICATION.md` (commit `561aa1952af271548b468764beaee488e2916500`).
- **Berörda filer i kodändringen:** `VADER/WeatherWatchRules.swift`, `VADER/VADERApp.swift`, `Tests/WeatherNotificationBudgetTests.swift`. Denna loggpost ändrar endast dokumentation.
- **Fortsatt kodgranskning:** följde den globala avstämningen i `WeatherNotificationScheduler.reconcileGlobally`, bakgrundshämtningen i `WeatherService.refreshMonitoredForecastsInBackground` och BGAppRefresh-registreringen i `VADERApp.swift`. Kodflödet bekräftar att bakgrundsuppgiften är begränsad till vanliga bevakade prognoser och att iOS styr när den körs. Det är fortfarande best-effort och kan inte garantera körning efter tvångsavslut.
- **Tester:** CI #1060 godkände XCTest och Release-build. Ingen fysisk iPhone-testning. Ingen verifiering av verklig notisleverans, kallstartsroutning, eller notiscenterbeteende har utförts.
- **Git:** `feature/frost-notification-audit`; kodcommit `de4a1d8`; verifieringsrapport commit `561aa195`; denna loggpost committas separat. PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Kvarstår:** signera/provisionera IPA med kompatibel metod och testa på fysisk iPhone: bakgrund/avslutad app, notisklick till rätt ort, kallstart, deduplicering, borttagna platser och att SMHI-notiser lämnas orörda.


## 2026-11-29 – Manuell iPhone-testplan för notiskedjan

- Fortsatt granskning av bakgrunds- och kallstartsflödet. Inga ytterligare verifierade kodfel identifierades i denna granskningsomgång.
- Lade till `docs/NOTIFICATION_DEVICE_TEST_PLAN.md` med 12 konkreta testfall: förgrund, bakgrund, tvångsavslut, rätt plats från notis, kallstart, upprepade klick, deduplicering, avstängd vakt, borttagen plats, SMHI-isolering, nekad behörighet och BGAppRefresh-diagnostik.
- Planen skiljer uttryckligen leverans av redan schemalagda lokala notiser från best-effort-bakgrundshämtning. Den beskriver också vad CI kan respektive inte kan bevisa.
- **Berörda filer:** `docs/NOTIFICATION_DEVICE_TEST_PLAN.md` (ny), `docs/DEVELOPMENT_LOG.md`.
- **Commit:** testplan `662753a97b57ca0a1a7d2a9999fd37f419dbad73`; utvecklingsloggen uppdateras i separat commit.
- **Tester:** dokumentationsgranskning mot befintlig implementation; inga kodtester kördes eftersom ingen produktionskod ändrades. Fysisk iPhone-testning är ännu inte genomförd.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** signerad installation och genomförande av testmatrisen. CI #1060:s osignerade IPA är inte direkt installerbar utan kompatibel signering/provisionering.


## 2026-11-29 – Granskning av borttagning och isolering av vädernotiser

- Granskade `WeatherNotificationScheduler.removeNotifications(latitude:longitude:)`, `removeAll()`, `clearLegacyWeatherNotificationsOnce()` samt identifieringsreglerna i `WeatherNotificationBudget`.
- Platsbunden städning tar bort platsens registerpost innan asynkron notiscenterstädning, ogiltigförklarar äldre schemaläggningsbatchar och kontrollerar att platsen fortfarande saknas innan levererade notiser tas bort. En snabb återläggning av samma koordinater skyddar därmed nya/återanvända aviseringar.
- Exakt prefix med avslutande punkt används vid platsmatchning. Befintligt XCTest täcker prefixkollisioner, andra platser och att SMHI-/övriga notiser inte väljs ut av Regnvakts städregler.
- `removeAll()` och global avstämning filtrerar på `regnvakt.weather.`; SMHI-namespace lämnas till den separata SMHI-hanteringen.
- Ingen verifierad koddefekt hittades i denna granskning. Ingen produktionskod ändrades.
- **Berörda filer:** endast `docs/DEVELOPMENT_LOG.md`.
- **Tester:** källkod och befintliga XCTest-fall granskade. Inga nya tester eller CI-körningar behövdes eftersom ingen kod ändrades. Fysisk iPhone-verifiering saknas fortfarande.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** signerad installation och genomförande av de 12 enhetstesterna i `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`, särskilt borttagning/återläggning och SMHI-isolering.


## 2026-11-29 – Återförsök när äldre notisstädning blir inaktuell

- Kodgranskningen hittade ett race i `clearLegacyWeatherNotificationsOnce()`: migreringsflaggan sattes före den asynkrona läsningen av väntande notiser. Om platsregistret ändrades innan callbacken kördes avbröts den säkra städningen, men flaggan förblev satt. Därmed kunde gamla Regnvakt-notiser bli kvar permanent eftersom migreringen inte försökte igen.
- Vid registerändring avbryts fortfarande städning med den gamla prefixlistan. Migreringsflaggan återställs nu och funktionen startas om mot det senaste registret. Därmed bevaras skyddet mot att radera nyare platsnotiser samtidigt som migreringen kan slutföras.
- **Berörd kodfil:** `VADER/WeatherNotificationScheduler.swift`.
- **Commit:** `4af39fcc6febcf19539e3743e7a34ada06903c8e`.
- **Tester:** ändringen inväntar GitHub Actions. Ingen lokal Xcode-körning eller fysisk iPhone-testning.
- **Övrigt:** CI #1066, som utlöstes av föregående dokumentationscommit, stod i kö vid senaste kontrollen. Den verifierar inte denna kodcommit; en ny körning för aktuell kod krävs.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge eller produktionsändring.
- **Kvarstår:** verifiera kompilering, XCTest, Release-bygge och IPA i CI. Därefter krävs fysisk enhetstestning av migrering och borttagning/återläggning.


## 2026-11-29 – CI #1067 godkänd: återförsök för äldre notisstädning

- CI #1067 (run `46240150569`) slutfördes med `success` för kodcommit `4af39fcc6febcf19539e3743e7a34ada06903c8e`.
- Samtliga elva arbetssteg passerade: checkout, Xcode-val, XcodeGen, appikon, projektgenerering, simulatorval, frost-/notis-XCTest, iOS device Release-build, IPA-paketering och artifact-uppladdning.
- Artifact `Regnvakt-unsigned-IPA`, ID `15302430840`, storlek 4 986 331 byte, SHA-256 `bf165349bece395315cfad38bd8413328accc10f5b15474bc9b07dabc43af1f4`. Skapad 2026-11-29 08:12:02 UTC och utgår 2026-12-13 08:12:00 UTC.
- **Berörd kodfil:** `VADER/WeatherNotificationScheduler.swift`. Kodcommitten innehåller återställning av migreringsflaggan och nytt försök mot aktuellt register när den asynkrona läsningen blivit inaktuell.
- **Verifiering:** CI bekräftar att XCTest-steget, Release-bygget och IPA-paketeringen passerar. Artifacten är avsiktligt osignerad; fysisk installation och notisleverans är inte verifierade. Inga påståenden görs om verkligt beteende på iPhone.
- **Git:** gren `feature/frost-notification-audit`; kodcommit `4af39fcc6febcf19539e3743e7a34ada06903c8e`; denna dokumentationspost committas separat. PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** granska retry-villkoret för att säkerställa att det bara kan upprepas vid verklig registerändring och inte skapa en tät återförsöksloop. Därefter fortsätter fysisk iPhone-testning enligt `docs/NOTIFICATION_DEVICE_TEST_PLAN.md` när signerad installation finns.


## 2026-11-29 – Granskning av SMHI-notisernas ägarskap

- Granskade SMHI-notisflödet i `VADER/NotificationInboxView.swift`, väderplatsflödet i `VADER/WeatherService.swift`, inställningarna i `VADER/NotificationSettingsView.swift` och presentationen i `VADER/VADERApp.swift`.
- SMHI använder separat identifieringsprefix (`smhi.`) och separat epoch/generationsskydd. SMHI-rensning filtrerar endast `smhi.`; vanlig väderprognosrensning filtrerar `regnvakt.weather.`. Den globala väderavstämningen räknar SMHI-pending separat och tar inte bort dem.
- SMHI-uppdateringen tar bort inaktuella SMHI-pending-ID:n utifrån aktuell aktiv varningsmängd. Den tar inte bort levererade notiser i den automatiska avstämningen. Användarens uttryckliga rensning av levererade notiser i inkorgen är en separat UI-åtgärd.
- Inställningen för samtliga aviseringar stänger uttryckligen av båda systemen; enskilda SMHI-inställningen rensar endast SMHI. Detta är avsiktligt och inte en oavsiktlig kollision mellan notisägare.
- **Berörda filer:** ingen produktionskod ändrad; granskningen dokumenteras i `docs/DEVELOPMENT_LOG.md`.
- **Tester:** statisk källkodsgranskning. Inga nya tester eller CI-körningar eftersom ingen kod ändrades. CI #1067 är godkänd för föregående kodcommit. Fysisk iPhone-verifiering saknas.
- **Git:** gren `feature/frost-notification-audit`; dokumentationscommit skapas separat efter kodcommit `4af39fcc6febcf19539e3743e7a34ada06903c8e`. PR #1 fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** signerad installation och testmatrisen på fysisk iPhone. Fortsatt granskning bör fokusera på faktisk leverans och kallstartsroute; SMHI-/vädervaktsägarskapet visar ingen identifierad raderingskollision i granskade flöden.


## 2026-11-29 – Granskning av notisklick och kallstartsroute

- Granskade payloadskapandet i `VADER/WeatherNotificationScheduler.swift`, valideringen i `VADER/WeatherWatchRules.swift`, delegate och route-store i `VADER/VADERApp.swift`, samt konsumtionen i `VADER/ContentView.swift` och platsöppningen i `VADER/WeatherService.swift`.
- Vanliga vädernotiser skickar både `locationID` och `place` i payloaden. Koordinaterna valideras innan de sparas, sparad route konsumeras på `ContentView.onAppear` om appen startar kallt, och en levande app hanterar NotificationCenter-händelsen. Öppningen går direkt till väderfliken och begär prognos för koordinaterna i notisen i stället för att utgå från favoritorten.
- Koordinatformatet skapas med fyra decimaler och valideras igen vid användning. Inga felaktiga destinationer accepteras av route-valideringen. SMHI-notiser saknar den vanliga väderplatsrutten och hanteras separat.
- Ingen verifierad koddefekt hittades i den statiska granskningen. Möjlig dubbel hämtning vid ett mycket snävt samtidighetsfönster mellan `onAppear` och eventleverans bedöms inte ändra destinationen, men bör observeras vid fysisk kallstartstestning; ingen spekulativ kodändring gjordes.
- **Berörda filer:** ingen produktionskod ändrad; endast `docs/DEVELOPMENT_LOG.md` uppdateras.
- **Tester:** statisk granskning av payload, validering och route-konsument. CI #1070 (run `46241745681`) körs fortfarande; XCTest-steget är aktivt och ännu inte färdigt vid loggtillfället. Ingen fysisk iPhone-testning.
- **Git:** gren `feature/frost-notification-audit`; senaste kodcommit `4af39fcc6febcf19539e3743e7a34ada06903c8e`; dokumentationscommit från föregående granskning `c2bef7239d77207e0007a19878cb1091b861b367`. PR #1 fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** invänta CI #1070 och granska eventuella test-/byggfel. Därefter krävs signerad installation och fysiska tester av bakgrundsleverans, kallstart, rätt ort, tvångsavslut och SMHI-isolering.


## 2026-11-29 – CI-status och korrigering av utvecklingsloggens nuläge

- Korrigerade dokumentets senast uppdaterad-datum till 2026-11-29.
- Korrigerade projektöversikten: frost-/notisrelaterad XCTest-svit finns och körs i CI. Detta ska inte förväxlas med fysisk iPhone-verifiering eller en etablerad UI-testsvit.
- CI #1070 (run `46241745681`) för dokumentationscommit `c2bef7239d77207e0007a19878cb1091b861b367` är nu slutförd med `success`. XCTest, Release-bygge, osignerad IPA-paketering och artifact-uppladdning passerade.
- CI #1071 (run `46241982824`) för aktuell dokumentationscommit `0302286b1c6482a14732f74bf4e8e3ccb1ab5bea`: XCTest-steget passerade. iOS device Release-bygge var fortfarande `in_progress` vid denna loggpost; paketering och uppladdning hade inte startat.
- **Berörda filer:** endast `docs/DEVELOPMENT_LOG.md`.
- **Tester:** ingen kod ändrad och inga nya tester tillagda. Status verifierad via GitHub Actions-jobbsteg.
- **Git:** `feature/frost-notification-audit`; kodbasens senaste verifierade kodcommit är `4af39fcc6febcf19539e3743e7a34ada06903c8e`. Denna loggpost uppdateras separat. PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** invänta CI #1071:s Release-bygge och IPA-paketering. Därefter krävs signerad installation och fysiska tester enligt `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`.


## 2026-11-29 – CI #1071/#1072 verifierade och IPA-kontroll

- CI #1071 (run `46241982824`, commit `0302286b1c6482a14732f74bf4e8e3ccb1ab5bea`) avslutades med `success`. XCTest, iOS device Release-build, osignerad IPA-paketering och artifact-uppladdning passerade.
- CI #1072 (run `46243274432`, commit `e770fbafb3be13f979784619e230dee410f842b1`) avslutades med `success`. Samtliga arbetssteg passerade: projektgenerering, XCTest, Release-build, IPA-paketering och artifact-uppladdning.
- Artifact från #1072: `Regnvakt-unsigned-IPA`, artifact ID `15303705493`, 4 986 329 byte, skapad 2026-11-29 08:45 UTC, utgång 2026-12-13 08:45 UTC.
- Artifact-ZIP hämtades och inspekterades lokalt. ZIP-SHA-256: `1109d348f5d5ded1e946e65a52a6258ea57c683830731e6d205a323ad81bf020`. Innehåller `VADER-unsigned.ipa`; appens Info.plist verifierar bundle ID `app.walnut8211.vadra`, version `1.0.1072`, build `1072.1`, och körbar fil finns.
- Signeringskontroll: ingen `embedded.mobileprovision` och ingen `_CodeSignature` finns i IPA:n. Den är därför **osignerad och inte direkt installerbar** utan separat giltig signering/provisionering.
- **Berörda filer:** endast `docs/DEVELOPMENT_LOG.md` i denna dokumentationsuppdatering. Ingen produktionskod ändrad.
- **Tester:** CI #1071 och #1072 samtliga steg godkända. Artifact #1072 nedladdad, ZIP verifierad och IPA-innehåll/metadata kontrollerade. Ingen fysisk iPhone-testning.
- **Git:** gren `feature/frost-notification-audit`; dokumentationscommit `e770fbafb3be13f979784619e230dee410f842b1` innehåller den tidigare statusrättningen. Denna uppdatering görs som separat dokumentationscommit. PR #1 är fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** signerad installation, fysisk testning enligt `docs/NOTIFICATION_DEVICE_TEST_PLAN.md` samt efterföljande dokumentation av faktiska resultat. Automatiskt grönt bygge bevisar inte iOS-bakgrundsleverans på enheten.


## 2026-11-29 – Återhämtning efter sent accepterad notis

- Granskning av samtidighet mellan global schemaläggning och UNUserNotificationCenter.add identifierade ett smalt race: en äldre batch kan bli avbruten efter att iOS accepterat en notis, medan en nyare batch redan har läst sin pending-snapshot. Om den äldre batchen då enbart lämnar städningen till den nyare batchen kan den sena notisen saknas i den nyare batchens snapshot och bli kvar som orphan.
- Åtgärdade återhämtningen: om den sena add-operationen fortfarande tillhör samma registry-generation tas just den notisen bort. Om en nyare generation har tagit över startas i stället en ny global reconciliation mot aktuell registry – även när den äldre tasken har avbrutits. Därmed förutsätter vi inte längre att den nyare batchens tidigare snapshot såg den sena add-operationen.
- Lade till en ren beslutsfunktion i WeatherWatchRules och två XCTest-fall som verifierar båda återhämtningsgrenarna.
- **Berörda filer:** VADER/WeatherWatchRules.swift, VADER/WeatherNotificationScheduler.swift, Tests/WeatherNotificationBudgetTests.swift.
- **Tester:** två nya enhetstester tillagda. CI #1073–#1076 var fortfarande aktiva/köade vid dokumentationstillfället; därför är den nya koden ännu inte CI-verifierad. Ingen fysisk iPhone-testning.
- **Git:** gren feature/frost-notification-audit; relevanta commits: 18ee4c63c8cbe41bb39a6cdd1c9ceb6f9b28ed22 (återhämtningsregel), 475713e926b31ef26d2f93e2d51aba71c3701802 (schemaläggarfix), 73c719ccf50a6e47c848936a9fda19b2d4b3aedf (XCTest) och b2f609560db4fcd4472cc6308d8c4f0230c59665 (kommentarförtydligande). PR #1 fortsatt Draft mot feature/wind-radar; ingen merge.
- **Kvarstår:** invänta CI för den nya koden och dokumentationen, granska samtliga test-/byggresultat och verifiera därefter notisflödet på signerad fysisk iPhone.


## 2026-11-29 – Unika versionsnummer och filnamn för varje IPA

- Granskade `.github/workflows/build.yml` och bekräftade att versionsräkningen redan baseras på GitHub Actions `GITHUB_RUN_NUMBER` och `GITHUB_RUN_ATTEMPT`: marknadsföringsversion `1.0.<run>`, buildnummer `<run>.<attempt>`.
- Förbättrade byggflödet så att samma versionsvärden förs vidare till paketeringen och kontrolleras mot appens byggda `Info.plist`. Paketeringen avbryts om `CFBundleShortVersionString` eller `CFBundleVersion` inte matchar de förväntade värdena.
- IPA-filen får nu ett versionsspecifikt filnamn, exempelvis `Regnvakt-1.0.1080-build-1080.1.ipa`. GitHub-artifact får motsvarande unika namn i stället för det tidigare konstanta namnet.
- **Berörd fil:** `.github/workflows/build.yml`.
- **Workflow-commit:** `8767030355c14a94658049114e44758e4f2ad31c`.
- **Verifiering:** workflow-filen återlästes från GitHub och kontrollerades för dynamisk appversion, buildnummer, Info.plist-validering och unika IPA-/artifactnamn. CI för ändringen inväntar registrering/körning; inget bygge för den nya workflow-ändringen är ännu bekräftat.
- **Ingen appkod ändrad.** Ingen IPA byggd med den nya namngivningen ännu. Ingen fysisk iPhone-testning.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft mot `feature/wind-radar`. Ingen merge.
- **Kvarstår:** invänta CI, verifiera att versionskontrollen passerar och att uppladdad artifact faktiskt har versionsspecifikt namn. Därefter ska samma namngivningsregel användas för varje nytt bygge.


## 2026-11-29 – CI #1082 verifierad: versionsmärkt IPA byggd och inspekterad

- GitHub Actions #1082 (run `46250295864`) för kodcommit `0e1576389903947227977afb228db5df5cd0ef36` avslutades med `success`. Samtliga steg passerade: projektgenerering, frost-/notistester, iOS device Release-bygge, IPA-paketering och artifact-uppladdning.
- Bygglogg och appens byggda `Info.plist` verifierar bundle ID `app.walnut8211.vadra`, appversion `1.0.1082`, buildnummer `1082.1`, bakgrundsläget `fetch` och BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh`.
- Artifact: `Regnvakt-1.0.1082-build-1082.1`, ID `15305484533`, 4 986 768 byte. Den nedladdade ZIP:ens SHA-256 är `894ce224749686d34e9f699c75a51825db4f1c89df7ea0a6fa8757f53d65072e`. Artifacten innehåller `Regnvakt-1.0.1082-build-1082.1.ipa`; både artifact-ZIP och IPA-ZIP klarade integritetskontroll. IPA:ns Info.plist verifierades direkt.
- Signeringskontroll: ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är osignerad och inte direkt installerbar utan separat giltig signering/provisionering.
- Xcode gav en icke-blockerande App Intents-metadata-varning eftersom projektet saknar AppIntents.framework-beroende. Tester, Release-bygge och paketering passerade.
- **Berörda filer:** `docs/CI-1082-VERIFICATION.md` och `docs/DEVELOPMENT_LOG.md`. Ingen produktionskod ändrad i denna verifieringsinsats.
- **Tester:** CI #1082 samtliga steg `success`; artifact nedladdad, SHA-256 kontrollerad, ZIP-integritet verifierad och inbäddad IPA samt Info.plist inspekterade. Ingen fysisk iPhone-testning.
- **Git:** gren `feature/frost-notification-audit`; verifierad kodcommit `0e1576389903947227977afb228db5df5cd0ef36`. Verifieringsrapporten skapades i commit `ddbde6d30062f405a5e57cc7b44562918a7a6e12`; denna loggpost uppdateras separat. PR #1 hålls öppen som Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** signerad installation och fysiska tester N01–N12 enligt `docs/NOTIFICATION_DEVICE_TEST_PLAN.md`. CI bevisar inte faktisk iOS-notisleverans eller att BGAppRefresh körs vid en viss tid.


## 2026-11-29 – CI #1084 och artifact verifierade

- CI #1084 (run `46251360108`) på dokumentationscommit `679ad9869be7de59647f7467e0f82d65f4f71e3f` avslutades med `success`. Samtliga steg passerade: frost-/notistester, iOS Release-bygge, Info.plist-kontroll, IPA-paketering och artifact-uppladdning.
- Artifact `Regnvakt-1.0.1084-build-1084.1`, ID `15306895333`, storlek 4 986 767 byte. Artifact ZIP SHA-256: `be0b03ffa4928bba4689c2cf66187a0b4f76ee83eeaae28d17bc3484eecf12a1`.
- Artifacten laddades ned och inspekterades. Innehåller `Regnvakt-1.0.1084-build-1084.1.ipa` (5 030 588 byte), IPA SHA-256 `b951aef3e9005510a4e5f43b410bf0ecc7c464a0e163e70516d95e78c0de4247`. Båda ZIP-arkiven klarade integritetskontroll.
- Inbäddad Info.plist verifierar bundle ID `app.walnut8211.vadra`, version `1.0.1084`, build `1084.1`, `UIBackgroundModes=fetch` och BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh`. Ingen `embedded.mobileprovision` eller `_CodeSignature` finns; IPA:n är osignerad.
- **Berörda filer:** `docs/CI-1082-VERIFICATION.md` och `docs/DEVELOPMENT_LOG.md`. Ingen produktionskod ändrad.
- **Tester:** CI #1084 samtliga steg success; artifact och inbäddad IPA nedladdade, SHA-256 beräknade, ZIP-integritet och appmetadata kontrollerade. Ingen fysisk iPhone-testning.
- **Git:** gren `feature/frost-notification-audit`; CI #1084 byggde commit `679ad9869be7de59647f7467e0f82d65f4f71e3f`. Uppföljningsrapport commit `5cbb9b81d8115130c8c573ebf1e2ec51f3e22d0b`; denna loggpost uppdateras separat. PR #1 fortsatt Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** signerad installation och fysiska notistester N01–N12. CI verifierar inte faktisk leverans på fysisk iPhone eller schemaläggning av BGAppRefresh av iOS.


## 2026-11-29 – CI #1086 verifierad: frosttester, Release-build och IPA

### Resultat
- GitHub Actions run #1086 (run ID `46252414938`) på commit `96d5e9a27ba490f094704818c1a28bd4ab0dbbb0` slutfördes med `success`.
- Samtliga steg godkändes: checkout, Xcode-val, XcodeGen, appikon, projektgenerering, simulatorval, frost-/notis-XCTest, iOS device Release build, IPA-paketering och artifact upload.
- Artifact: `Regnvakt-1.0.1086-build-1086.1`, ID `15306848377`, 4 986 765 byte. ZIP SHA-256: `b81255aaa3cd21f1daf54cec4cd1dcaba076e8e1f6f3d99b7fa1587feb2fbfda`.
- Inbäddad IPA: `Regnvakt-1.0.1086-build-1086.1.ipa`, 5 030 588 byte. IPA SHA-256: `ddade70387de0f15f9021c95ebf8422354772d2f37bd731e159d24d1d0fefc0e`.
- Både artifact-ZIP och IPA klarade integritetskontroll (`testzip() = None`).
- IPA Info.plist verifierad: bundle ID `app.walnut8211.vadra`, version `1.0.1086`, build `1086.1`, BGTaskScheduler identifierare `app.walnut8211.vadra.weather-refresh` och background mode `fetch`.
- IPA saknar `embedded.mobileprovision` och `_CodeSignature`: bygget är fortsatt osignerat och inte direkt installerbart utan separat giltig signering/provisionering.

### Filer och verifiering
- Ingen appkod ändrades i denna verifieringsinsats.
- Artifact laddades ned och ZIP-innehåll, IPA, Info.plist och signeringsstatus inspekterades lokalt.
- XCTest och Release-build är verifierade i CI. Fysisk iPhone-leverans, kallstartsroute och faktisk BGAppRefresh-körning är fortfarande ej verifierade.

### Git och nästa steg
- Branch: `feature/frost-notification-audit`.
- Verifierad head: `96d5e9a27ba490f094704818c1a28bd4ab0dbbb0`.
- PR #1 hålls öppen som Draft mot `feature/wind-radar`; ingen merge.
- Nästa blockerare för N01–N12 är en signerad installation på fysisk iPhone. Fortsätt inte beskriva notiskedjan som färdig innan enhetstesterna är genomförda.


## 2026-11-29 – CI #1087 verifierad: frosttester, Release-build och IPA

### Resultat
- GitHub Actions run #1087 (run ID `46255009230`) på commit `573406ef29e3ed0901975641df4ee19aae3048ce` slutfördes med `success`.
- Samtliga steg godkändes: checkout, Xcode-val, XcodeGen, appikon, projektgenerering, simulatorval, frost-/notis-XCTest, iOS device Release build, IPA-paketering och artifact upload.
- Artifact: `Regnvakt-1.0.1087-build-1087.1`, ID `15307993363`, 4 986 770 byte. Artifact ZIP SHA-256: `c612a23d4f603ecce5d400defa1d7dda16929375ba62994219b5fb9b56f584fe`.
- Inbäddad IPA: `Regnvakt-1.0.1087-build-1087.1.ipa`, 5 030 588 byte. IPA SHA-256: `6fca9662614efab3c3f9c0b699278884e5cde858f1ef64b2ad3e871dce411ffc`.
- Både artifact-ZIP och IPA klarade integritetskontroll (`testzip() = None`).
- IPA Info.plist verifierad: bundle ID `app.walnut8211.vadra`, version `1.0.1087`, build `1087.1`, BGTaskScheduler-identifieraren `app.walnut8211.vadra.weather-refresh` och background mode `fetch`.
- IPA saknar `embedded.mobileprovision` och `_CodeSignature`: bygget är osignerat och inte direkt installerbart utan separat giltig signering/provisionering.

### Filer och verifiering
- Endast `docs/DEVELOPMENT_LOG.md` uppdateras i denna dokumentationsinsats; ingen appkod ändras.
- Artifact laddades ned och ZIP-innehåll, IPA, Info.plist och signeringsstatus inspekterades lokalt.
- XCTest, Release-build och IPA-paketering är verifierade i CI. Fysisk iPhone-leverans, kallstartsroute och faktisk BGAppRefresh-körning är fortfarande ej verifierade.

### Git och nästa steg
- Branch: `feature/frost-notification-audit`.
- Verifierad build-commit: `573406ef29e3ed0901975641df4ee19aae3048ce`.
- Dokumentationsändringen kräver en egen CI-körning; den ska följas upp innan den betraktas som verifierad.
- PR #1 hålls öppen som Draft mot `feature/wind-radar`; ingen merge.
- Nästa blockerare för N01–N12 är en signerad installation på fysisk iPhone. Notiskedjan är inte färdigverifierad förrän enhetstesterna är genomförda.


## 2026-11-30 – Radarstabilitet: frigör playback-gate vid varje MapLibre-idle

- Granskning av `RadarMapView.swift` hittade en kant i synkroniseringen mellan MapLibre och radaruppspelningen: `mapViewDidBecomeIdle` returnerade direkt om listan med pensionerade radar-lager var tom. Callbacken som återöppnar `radarFrameReady` kunde därmed utebli vid idle efter exempelvis stilomladdning eller när inget äldre lager fanns att städa.
- Ändrade idle-hanteraren så att den alltid signalerar `onRadarFrameReady()` när kartan nått idle. Om MapLibre-stilen finns städas eventuella pensionerade lager först; om stilen saknas frigörs playback-gaten ändå.
- Ändringen påverkar endast synkroniseringen för radaruppspelning. Den ändrar inte val av radarkälla, bild-/tile-URL:er eller lageropacitet.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Tester:** ingen lokal Xcode-/iOS-körning tillgänglig i denna miljö. CI ska verifiera kompilering och befintliga XCTest. Fysisk iPhone-verifiering av playback, frame rendering och blinkning återstår.
- **Git:** gren `feature/frost-notification-audit`; kodcommit `8a0354b2d053e2d5055940ab8ec9f9f8603b3ee8`, dokumentationscommit `fbd45f5c95404f840a4852a786acd53b7df6c6a1`. CI-körning har ännu inte kunnat hämtas via commit-kopplingen. PR #1 hålls Draft och mergas inte.
- **Kvarstår:** verifiera att playback fortsätter efter uppdatering/stilomladdning, att gamla radarframes ligger kvar tills nästa frame renderats och att inga lager ackumuleras. Därefter fortsätter separat granskning av cache, tile-fel och nederbördens visuella stabilitet.


## 2026-11-30 – Fördjupad granskning av MapLibre-radarens tile-livscykel

- CI #1095 (run `46324673254`) har startat för radarändringen. Vid senaste kontroll var frost-/risk-XCTest fortfarande `in_progress`; Release-build och IPA-paketering hade ännu inte startat. Inget slutresultat kan därför rapporteras.
- Granskning av `VADER/RadarMapView.swift` visar att `mapViewDidBecomeIdle` används för att pensionera föregående radarlager. MapLibre-dokumentationen beskriver idle som att kartans för närvarande begärda tiles har laddats och övergångar avslutats, men det finns fortfarande ett behov av att skilja lyckad tile-rendering från tile-fel för just den aktiva radarkällan.
- MapLibre Native tillhandahåller delegate-callbacken `tileDidTriggerAction` med `sourceID`, vilket kan användas för att identifiera tile-händelser för Regnvakts egna radar-source-ID:n. Den exakta enum-API:n för den låsta MapLibre-versionen (SwiftPM från 6.31.0) måste kontrolleras mot den version som CI faktiskt löser innan kod läggs till.
- Nuvarande implementation tar bort föregående lager vid idle utan att först kontrollera om tiles för det nya radar-source-ID:t rapporterat fel. Detta är en konkret möjlig orsak till att ett nytt lager kan bli ofullständigt samtidigt som det gamla tas bort. Det är en kodgranskningshypotes, inte en bekräftad rotorsak till användarens blinkningsproblem.
- **Ingen appkod ändrades i denna granskningsomgång.** Ingen lokal Xcode-kompilering eller fysisk iPhone-testning har utförts.
- **Nästa steg:** verifiera `MLNTileOperation`-värdena i exakt MapLibre 6.31.x-resolverad SDK och implementera därefter källspecifik tile-feldetektering. Vid fel ska föregående fungerande radarframe behållas; basemap-/moln-/nederbördstiles får inte felaktigt markera radarkällan som misslyckad.
- Branch `feature/frost-notification-audit`; PR #1 fortsatt Draft och ej mergad. Ingen ny IPA ska betraktas som testklar innan CI slutförts och signerad enhetstestning är möjlig.


## 2026-11-30 – MapLibre 6.31 tile-callback API verifierad

- Hämtade `platform/darwin/src/MLNTileOperation.h` från MapLibre Native-taggen `ios-v6.31.0`. Enum-värdena omfattar `RequestedFromCache`, `RequestedFromNetwork`, `LoadFromNetwork`, `LoadFromCache`, `StartParse`, `EndParse`, `Error`, `Cancelled` och `NullOp`. Swift-importerat felvärde används som `.error`.
- Samma tagg har `MLNMapViewDelegate.tileDidTriggerAction(_:x:y:z:wrap:overscaledZ:sourceID:)`; callbacken innehåller alltså den tile-källa som rapporterar felet. Metoden är markerad som inte trådsäker i SDK-headern. Eventuell implementation måste därför vara lättviktig och synkronisera state säkert innan UI-/MapLibre-stil ändras.
- MapLibre beskriver `mapViewDidBecomeIdle` som att alla för tillfället begärda tiles har laddats och övergångar avslutats. Detta innebär inte att varje tile lyckades; tile-fel rapporteras separat via `.error`.
- Viktig begränsning: callbacken är en global kart-delegate-händelse, även om den innehåller `sourceID`. Det finns ingen verifierad per-source "alla tiles klara"-callback. Därför kan vi använda den för att känna igen fel på Regnvakts radar-source, men inte för att bevisa att en viss radarkälla är helt laddad enbart genom att vänta på `sourceDidChange`.
- **Teknisk riktning:** koppla fel till det unika radar-source-ID:t och den aktuella frame-generationen. Vid fel på den inkommande aktiva radarkällan ska den tidigare fungerande källan inte pensioneras. Fel från baskartan eller moln-/prognoslagren ska ignoreras av radarens fallbacklogik. En kort felhistorik per source/generation och explicit hantering av callbackens trådkontext krävs.
- **Ändringar:** endast dokumentation i denna arbetsomgång; ingen appkod ändrad. MapLibre API verifierad mot taggen `ios-v6.31.0`; Regnvakts faktiska CI-resolverade package revision är ännu inte tillgänglig i repot (XcodeGen-genererat projekt, ingen incheckad `Package.resolved` på de kontrollerade sökvägarna).
- CI #1095 (run `46324673254`) var fortfarande `in_progress` vid senaste statuskontroll; XCTest-steget körde och device build/IPA-paketering väntade. Inget slutresultat ännu.

 
## 2026-11-30 – Bevara senaste fungerande radarframe vid tile-fel

- Implementerade källspecifik tile-feldetektering i `VADER/RadarMapView.swift` via MapLibre-delegatecallbacken `tileDidTriggerAction`. Endast `.error` från source-ID:n med prefixet `regnvakt-radar-source-` registreras; fel från baskarta och andra lager påverkar inte radarens fallback.
- Callbacken gör ingen ändring av MapLibre-stil eller UI-state. Den registrerar endast source-ID under `NSLock`; rollback och lagerändringar görs i `mapViewDidBecomeIdle`.
- När den aktiva radarkällan har rapporterat tile-fel tas det misslyckade inkommande lagret bort och föregående lager återställs som aktivt. Om ingen tidigare frame finns tas det misslyckade lagret bort och nästa SwiftUI-uppdatering får möjlighet att försöka igen genom att `appliedIdentity` nollställs.
- Vid idle utan registrerat fel fortsätter befintlig städning av föregående lager. Playback-gaten frigörs även efter rollback.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Tester:** ingen lokal Xcode-/iOS-kompilering tillgänglig. CI måste verifiera Swift-signaturen mot den faktiskt resolverade MapLibre 6.31.x-versionen, kompilering och XCTest. Ingen fysisk iPhone-testning; förbättringen är därför implementerad men inte verifierad i faktisk tile-rendering.
- **Git:** branch `feature/frost-notification-audit`; kodcommit `a9a3de9f36bd30eb533cbcafd8d246e0a2613f60`. PR #1 hålls Draft mot `feature/wind-radar`; ingen merge.
- **Kvarstår:** kontrollera CI-resultat, testa misslyckade tile-requests och återgång till föregående frame på fysisk iPhone, samt kontrollera att fel från andra source-ID:n ignoreras. Den här ändringen bevisar inte att alla rapporterade blinkningar är lösta.

 
## 2026-11-30 – Städa tile-fel när radar-source tas bort

- Kompletterade tile-felhanteringen med explicit städning av felregistreringar när en radar-source pensioneras eller rensas. Detta förhindrar att sena/äldre fel-ID:n blir kvar i koordinatorns felmängd efter att källan tagits bort.
- Felmängden nollställs även vid omladdning av MapLibre-stilen, då alla aktiva och pensionerade source-referenser återställs.
- Städning sker under samma `NSLock` som registrering och konsumtion av tile-fel; inga MapLibre-stilobjekt nås från tile-callbacken.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Tester:** ännu ingen CI-körning för denna komplettering och ingen lokal Xcode-kompilering. CI behöver verifiera syntax/API och befintliga tester. Fysisk iPhone-verifiering saknas.
- **Git:** branch `feature/frost-notification-audit`; kodcommit `87d95139dd07e7d7cff86a9a69e96c4a46a2ba02`. PR #1 fortsatt Draft, ej mergad.
- **Kvarstår:** CI för den nya commitserien, samt fysisk kontroll av tile-fel, frame rollback, playback och minnes-/lagerstädning.

 
## 2026-11-30 – Korrigera ordningen vid rensning av radar-felstatus

- Kodgranskning hittade ett ordningsfel i grenen där radarflödet töms: `activeRadarSourceID` sattes till `nil` innan dess ID samlades in för att rensa tile-felstatus. Den aktiva källans eventuella felpost kunde därför bli kvar.
- Korrigerade genom att samla alla source-ID:n som ska rensas innan aktiva referenser nollställs.
- Lade även till rensning av felstatus för pensionerade sources när en ny frame appliceras och gamla lager tas bort.
- CI #1101 (run `46365069124`) körde vid kontrollen frost-/risk-XCTest; Release-build och IPA-paketering väntade. Den körningen omfattar inte den nya korrigeringen i commit `9a67cfb154f5cbdc35dc77f92f1c51b558b8e47d`.
- **Berörd fil:** `VADER/RadarMapView.swift`; endast riktad ändring av ordningen för felstatusrensning.
- **Tester:** ingen lokal Xcode-kompilering. CI #1101 inväntas för den tidigare koden; korrigeringen behöver egen CI-körning. Ingen fysisk iPhone-testning.
- **Git:** branch `feature/frost-notification-audit`; kodcommit `9a67cfb154f5cbdc35dc77f92f1c51b558b8e47d`. PR #1 fortsatt Draft, ej mergad.
- **Kvarstår:** CI för korrigeringen och kontroll av sena tile-callbacks efter att source tagits bort. Fysisk verifiering av rollback och radaruppspelning återstår.


## 2026-11-30 – Ignorera sena tile-fel från borttagna radar-källor

- Kodgranskning identifierade ett återstående livscykelfall: MapLibre kan rapportera en sen tile-callback efter att en radarkälla redan tagits bort. Den tidigare felhanteringen filtrerade på radar-prefix men kunde därför registrera ett fel för en källa som inte längre ägs av koordinatorn.
- Införde trackedRadarSourceIDs, synkroniserad med samma NSLock som felmängden. En ny radar-source registreras innan den läggs till i MapLibre-stilen. Tile-callbacken registrerar .error endast om source-ID fortfarande är spårat.
- När en källa pensioneras/rensas tas den bort ur både felmängden och spårningsmängden. Vid omladdning av stilen nollställs båda mängderna. Callbacken fortsätter att endast hantera lokalt state; inga MapLibre-style- eller UI-objekt nås från callbacken.
- **Berörd fil:** VADER/RadarMapView.swift.
- **Tester:** ingen lokal Xcode-kompilering eller fysisk iPhone-testning. CI #1102 (run 46365539116) har startat för tidigare kodcommit 9a67cfb...; den omfattar inte denna nya ändring. En ny CI-körning för commit cb6ea3b61a772df2dcf0cd6e84324d8474505936 måste verifieras.
- **Git:** branch feature/frost-notification-audit; kodcommit cb6ea3b61a772df2dcf0cd6e84324d8474505936. PR #1 fortsatt Draft, ej mergad.
- **Kvarstår:** CI för denna ändring, verifiering av sena callbacks och rollback på fysisk iPhone, samt separat granskning av moln-/nederbördslager och radartidslinjens UI.


## 2026-11-30 – Bevara spårning av återställd radarkälla

- Vid eftergranskning av den nya källspårningen hittades ett följdfel i rollback-grenen: felrensningen avregistrerande även den senast fungerande pensionerade källan, trots att den återställdes som aktiv radarframe.
- Ändrade urvalet så att endast den misslyckade källan och äldre pensionerade källor avregistreras. Den återställda fallback-källan behåller sin registrering och kan därmed fortsätta rapportera tile-fel.
- **Berörd fil:** VADER/RadarMapView.swift.
- **Tester:** ingen lokal Xcode-kompilering eller fysisk iPhone-testning. CI #1104 byggdes för föregående kodcommit cb6ea3b... och kan inte verifiera denna komplettering. En ny CI-körning för kodcommit 39acc4fa0c897d74354d6166c08a099a600b1a51 inväntas.
- **Git:** branch feature/frost-notification-audit; kodcommit 39acc4fa0c897d74354d6166c08a099a600b1a51. PR #1 fortsatt Draft, ej mergad.
- **Kvarstår:** CI för denna commit, därefter fysisk verifiering av rollback och sena tile-callbacks. Ingen IPA godkänns innan rätt commit passerat CI.


## Radar tile recovery – CI #1106 verifierad 2026-11-30

### Resultat
- Kodcommit `39acc4fa0c897d74354d6166c08a099a600b1a51` (`Keep rollback radar source tracked after recovery`) byggdes i CI #1106, run `46366206152`, med resultat `success`.
- Samtliga steg passerade: Xcode/XcodeGen, appikon, projektgenerering, frost-/risk-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact-uppladdning.
- Artifact: `Regnvakt-1.0.1106-build-1106.1`, ID `15353495320`, ZIP 4 991 228 byte.
- ZIP och inbäddad IPA klarade ZIP-integritetskontroll. ZIP SHA-256: `50a5ebd7aa7c535461946966c6c266beb5061c2b292c9a6958d07b21c74b0a4b`. IPA SHA-256: `6abe39c82588ae383800ac52b286318e79fa3564154922bce342a93b31fd9027`.
- IPA Info.plist verifierar bundle ID `app.walnut8211.vadra`, version `1.0.1106`, build `1106.1`, background mode `fetch` och BGTaskScheduler-ID `app.walnut8211.vadra.weather-refresh`.
- Ingen `embedded.mobileprovision` eller `_CodeSignature` finns. IPA:n är osignerad och inte direkt installerbar utan giltig signering/provisionering.

### Dokumentation och PR
- Dokumentationscommit `ac5427ae04aa2441dfd454129c1cbd0cf196ffbd` byggdes i CI #1107, run `46366222255`, också med resultat `success`.
- PR #1 är fortsatt öppen som Draft, head `ac5427a`, base `feature/wind-radar`. Ingen merge utförd.

### Filer, tester och kvarstående arbete
- Kodändring i denna verifiering: `VADER/RadarMapView.swift` (rollback ska avregistrera misslyckad källa och äldre retired-källor men behålla återställd fungerande fallback-källa tracked).
- Dokumentation: `docs/DEVELOPMENT_LOG.md`.
- Automatiserade frost-/risk-XCTest och iOS device Release-build passerade i CI #1106.
- Artifact ZIP/IPA laddades ned och inspekterades; integritet och appens versionsmetadata verifierades.
- Ingen fysisk iPhone-testning. Radarens verkliga tile-fel/rollback, kartans moln-/nederbördslager och notiser i bakgrund/kallstart är fortfarande ej verifierade på enhet.
- Nästa steg: fortsätt med separat granskning av radarens moln- och nederbördslager efter denna gröna baseline. PR hålls Draft tills enhetstestning och granskning är klar.


## Moln- och nederbördsmarkörer – visuell täthetsjustering 2026-11-30

### Ändring
- `VADER/RadarMapView.swift`: molnmarkörernas radie sänkt från 8 till 5 punkter och oskärpa från 0,85 till 0,35. Opacitetsskalan sänkt marginellt.
- Nederbördstypens geografiskt förankrade modellmarkörer har fått radie 10 i stället för 26 punkter, opacitet 0,68 i stället för 0,58 och oskärpa 0,35 i stället för 0,82.
- Syftet är att minska sammansmältning av närliggande modellpunkter till stora klumpar och göra enskilda områden mer urskiljbara. Detta är en visuell hypotes baserad på källkodens tidigare symbolstorlek, inte ännu ett bekräftat användartest.

### Verifiering
- Kodcommit: `e4f7b7641e67cf7bf2945e2328ea40bbad0b894f` på `feature/frost-notification-audit`.
- CI för denna commit inväntas. Ändringen är inte ännu byggverifierad eller testad på fysisk iPhone.
- Kontrollera efter installation att kartan fortfarande visar tillräckligt sammanhängande nederbördsområden, att molnmarkörerna inte längre flyter ihop och att zoomnivåer i hela Sverige fungerar visuellt.
- Ingen merge; PR #1 hålls Draft.


## 2026-11-30 – Radar content clearance above bottom navigation
- User tested build 1.0.1110 and shared a screenshot of the radar screen.
- The screenshot shows the lower nowcast chart/timeline continuing behind the floating bottom tab bar. The radar page is a ScrollView with a fixed 112 pt bottom content inset, which is insufficient for the current tab bar footprint on the tested device.
- Increased the ScrollView bottom content padding from 112 to 190 pt in `VADER/RadarMapView.swift` so the final content can scroll fully above the tab bar. This does not change the radar map height or playback slider.
- Code commit: `242b89ccb27b064eee3f58912e2b7991ac52aae8`.
- Validation pending: CI build/test and physical iPhone confirmation. No IPA generated from this change yet.
- The screenshot also reports SMHI reserve source HTTP 401 (Basic realm=Secured) while LibreWXR is displayed. This is recorded as a separate provider-authentication issue and was not changed in this UI fix.
- PR #1 remains Draft and unmerged.


## 2026-11-30 – Radar playback transition smoothing
- User reported that precipitation motion looks unnatural during radar sequence playback.
- Source review found a 2.0-second playback beat and a 100 ms MapLibre raster tile fade. Frames are advanced only after MapLibre reports the previous frame is ready, so actual cadence can vary with tile/network loading.
- Updated playback beat to 2.5 seconds and incoming raster tile fade to 650 ms. This aims to soften the visual hand-off while retaining the existing previous-frame fallback and readiness gate.
- No synthetic/interpolated precipitation frames are generated; the animation still represents the timestamps supplied by the provider.
- Code commit: `fdd550f029d4733d4574ac2755ada44c591acb87`.
- Validation pending: CI and physical iPhone playback test. No IPA generated from this change yet.
- Existing bottom navigation clearance change is in code commit `242b89ccb27b064eee3f58912e2b7991ac52aae8`; its CI runs #1111/#1112 were still in progress at the time of this entry.
- PR #1 remains Draft and unmerged.


## 2026-11-30 – Ta bort SMHI 401 från ordinarie radaruppdatering

- Efter användarens skärmbild av build 1.0.1110 granskades den aktiva källkoden mot tidigare dokumenterat beslut. Dokumentationen angav att SMHI QCOMP inte skulle användas i normal live-drift innan en offentlig, oautentiserad endpoint verifierats, men `loadFrames` försökte fortfarande SMHI först.
- Korrigerade ordningen i `VADER/RadarMapView.swift`: LibreWXR är nu primär källa och dess senaste observerade tile valideras före aktivering. RainViewer används som oberoende reserv och dess senaste observerade tile valideras på samma sätt.
- SMHI QCOMP-koden behålls isolerad för eventuell framtida verifiering, men anropas inte längre i normal radaruppdatering. Därmed ska appen inte längre visa SMHI:s HTTP 401 Basic realm-felet vid varje uppdatering.
- Om LibreWXR misslyckas visas dess fel endast när även RainViewer måste användas. Om LibreWXR fungerar ska ingen SMHI-felstatus visas.
- **Berörd kodfil:** `VADER/RadarMapView.swift`.
- **Kodcommit:** `8cb8f236ff29920a55036e5694fa0e86a2d25bec` på `feature/frost-notification-audit`.
- **Tester:** ändringen är ännu inte CI-byggd eller testad på fysisk iPhone. Nästa CI ska verifiera kompilering, XCTest och IPA-paketering. Enhetstest ska bekräfta att LibreWXR väljs utan SMHI-anrop och att RainViewer används om LibreWXR inte kan valideras.
- **Begränsning:** detta ändrar inte SMHI-varningsflödet eller vädervakternas notiser. Det gäller endast valet av live-radarkälla.
- PR #1 hålls Draft och ommergad. Ingen produktionsgren har ändrats.


## 2026-11-30 – Begränsa parallella CI-körningar och XCTest-timeout

- Två efterföljande PR-körningar (#1115 och #1116) stod samtidigt länge på samma steg, `Run frost risk unit tests`, medan förberedelserna passerat. Jobbloggarna kunde inte hämtas från GitHub (BlobNotFound), så det finns inget bekräftat underlag för att peka ut en specifik XCTest- eller simulatorrotorsak.
- För att minska konkurrens mellan flera macOS-simulatorjobb infördes workflow-level concurrency per PR/ref med `cancel-in-progress: true`. Nyare PR-commit ersätter därmed äldre överflödiga körningar i samma grupp.
- XCTest-steget har nu en egen `timeout-minutes: 15`, så ett fastnat teststeg avbryts tydligt innan hela jobbets 45-minutersgräns.
- Ingen ändring gjordes i själva testfallen eller radarlogiken som en gissad lösning på den saknade loggen.
- **Berörd fil:** `.github/workflows/build.yml`.
- **Workflow-commit:** `ae512f2b32a3ddf8474cacfecc1d1d7d0010320a`.
- **Tester:** GitHub Actions-körning för denna workflowändring inväntas. Befintliga #1115/#1116 hade ännu inte passerat XCTest vid kontrollen. Ingen lokal Xcode-miljö tillgänglig och ingen fysisk iPhone-testning utförd.
- **Git:** branch `feature/frost-notification-audit`; PR #1 fortsatt Draft och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** bekräfta att den nya concurrency-regeln behåller senaste PR-körningen, att XCTest avslutas inom timeout och att Release-build/IPA-paketering passerar. Därefter verifiera radarvalet på fysisk iPhone.


## 2026-11-30 – CI safeguards verifierade och IPA 1.0.1118 byggd

- GitHub Actions #1118, run ID `46378847198`, commit `aea129e186dda3fd44d04a2cce05e65d18b734c4`: **completed / success**.
- Samtliga steg godkända: Xcode/XcodeGen, appikon, projektgenerering, simulatorval, frost-/risk-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact upload.
- Äldre run #1117 avbröts av concurrency-regeln. Tidigare #1115 och #1116 avslutades också med success. #1118 bekräftar därmed att den senaste workflow-konfigurationen kan gå hela vägen igenom.
- Artifact: `Regnvakt-1.0.1118-build-1118.1`, ID `15357279484`, ZIP 4 985 909 byte.
- ZIP-integritet: OK. IPA-integritet: OK.
- IPA: `Regnvakt-1.0.1118-build-1118.1.ipa`, 5 029 023 byte, SHA-256 `b3aa46855e753cd64f87851ad65d31363068f55ca3c9345374219da63d853a9a`.
- Verifierad Info.plist: bundle ID `app.walnut8211.vadra`, version `1.0.1118`, build `1118.1`, bakgrundsläge `fetch`, BGTaskScheduler-ID `app.walnut8211.vadra.weather-refresh`.
- IPA saknar `embedded.mobileprovision` och `_CodeSignature`; den är osignerad och kräver signering/provisionering före installation.
- **Testomfång:** automatiserade GitHub XCTest och Release-build passerade. Ingen fysisk iPhone-verifiering av radarutseende, leverantörsbyte eller notisbeteende har gjorts i denna arbetsinsats.
- **Berörda filer i tidigare workflow-commit:** `.github/workflows/build.yml`; dokumentationsändringen här gäller `docs/DEVELOPMENT_LOG.md`.
- **Workflow-commit:** `aea129e186dda3fd44d04a2cce05e65d18b734c4`. **Dokumentationscommit:** inväntar GitHub-svar.
- **Branch:** `feature/frost-notification-audit`. PR #1 är fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** installera via användarens signeringsflöde och testa visuellt på iPhone. Kontrollera särskilt om moln-/nederbördsmarkörer, radaranimation och LibreWXR→RainViewer-fallback beter sig korrekt i verklig nätverksmiljö.


## 2026-11-30 – CI #1119 och IPA 1.0.1119 verifierad

- GitHub Actions #1119, run ID `46380570852`, commit `f1ce3d4e8ca752daf373203aa75a2d230dfc1ffb`: **completed / success**.
- Samtliga steg godkända: Xcode/XcodeGen, appikon, projektgenerering, simulatorval, frost-/risk-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact upload.
- Artifact ID `15358777647`, namn `Regnvakt-1.0.1119-build-1119.1`, ZIP 4 985 892 byte. ZIP integrity test: OK.
- IPA `Regnvakt-1.0.1119-build-1119.1.ipa`, 5 029 025 byte. IPA ZIP integrity test: OK.
- Verifierad Info.plist: bundle ID `app.walnut8211.vadra`, version `1.0.1119`, build `1119.1`, `UIBackgroundModes = fetch`, BGTaskScheduler-ID `app.walnut8211.vadra.weather-refresh`.
- Ingen `embedded.mobileprovision` eller `_CodeSignature`: IPA är osignerad och kräver signering/provisionering före installation.
- SHA-256 IPA: `66887f69a7ae9a9630335361002ca5a0337314bfe913846a1ca97a322b62479d`. ZIP: `35e09b1e3719230615f92cc9eefbdc0bcad870f41a046015f31cfd4b41fdec3c`.
- **Testomfång:** automatiserade XCTest och iOS Release-build passerade. Ingen fysisk iPhone-verifiering av radarens visuella utseende eller nätverksfallback har utförts.
- **Filer:** `.github/workflows/build.yml` (concurrency och XCTest-timeout från commit `ae512f2b)); `docs/DEVELOPMENT_LOG.md` (tidigare och denna dokumentation). Ingen ny appkod ändrad i denna arbetsinsats.
- **Branch:** `feature/frost-notification-audit`. PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** fysisk iPhone-testning via användarens signeringsflöde; kontrollera radaranimation, moln-/nederbördsmarkörer, UI och leverantörsstatus.


## 2026-11-30 – Radarstart vid senaste observerade frame

- Kodgranskning visade att LibreWXR returnerar en tidsordnad sekvens med både historiska observationer och framtida nowcast-frames.
- `refreshRadar()` valde tidigare alltid `frames.count - 1`, vilket innebär att appen kunde starta på en framtida prognosframe i stället för den senaste observerade radarn.
- Lade till `latestObservedFrameIndex`, som väljer sista frame med tidsstämpel mindre än eller lika med aktuell tid. Om ingen sådan frame finns används sista tillgängliga frame som defensiv fallback.
- Scrubberns index synkroniseras med den valda startframen.
- Uppspelningen kan därefter fortsätta framåt från observationen in i nowcast-sekvensen, utan att skapa syntetiska väderdata.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Kodcommit:** `aa5d5daea8d6a4f8252eaebdb4fe011587240096`.
- **Tester:** ändringen inväntar GitHub Actions XCTest och Release-build. Ingen fysisk iPhone-verifiering utförd.
- **Branch:** `feature/frost-notification-audit`; PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** verifiera byggkedjan och testa att tidslinjen startar vid senaste observation på fysisk enhet.


## 2026-11-30 – Radarstart verifierad i CI och IPA 1.0.1122

- GitHub Actions #1122, run ID `46384408006`, commit `366cc4fcced77f90592cdf8ab13194742f832bd5`: **completed / success**.
- Samtliga steg godkända: Xcode/XcodeGen, appikon, projektgenerering, simulatorval, frost-/risk-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact upload.
- Artifact ID `15360389992`, `Regnvakt-1.0.1122-build-1122.1`, ZIP 4 986 078 byte.
- Nedladdad IPA `Regnvakt-1.0.1122-build-1122.1.ipa`, 5 029 460 byte. IPA ZIP integrity test: OK.
- Verifierad Info.plist: bundle ID `app.walnut8211.vadra`, version `1.0.1122`, build `1122.1`, minimum iOS `17.0`, `UIBackgroundModes = fetch`, BGTaskScheduler-ID `app.walnut8211.vadra.weather-refresh`.
- IPA saknar `embedded.mobileprovision` och `_CodeSignature`; den är osignerad och kräver signering/provisionering före installation.
- SHA-256 IPA: `ef652de5ed40c9fa5e07d2a5326584c857ebcd148d9eea924f71ea638f585fbd`.
- **Testomfång:** automatiserade GitHub XCTest och iOS Release-build passerade; IPA-arkivet och centrala metadata verifierades lokalt. Ingen fysisk iPhone-installation eller visuell verifiering av radarens startposition/animation har gjorts.
- **Berörda appfiler:** `VADER/RadarMapView.swift` (kodcommit `aa5d5daea8d6a4f8252eaebdb4fe011587240096`); denna post dokumenterar CI och artifact. **Dokumentationsfil:** `docs/DEVELOPMENT_LOG.md`.
- **Branch:** `feature/frost-notification-audit`. PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** fysisk iPhone-testning efter signering, särskilt att radarens tidslinje startar vid senaste observation och att uppspelningen övergår naturligt till nowcast. Följ upp moln-/nederbördsmarkörer och leverantörsfallback i verklig nätverksmiljö.


## 2026-11-30 – Förhindra tidsmässigt hopp bakåt vid radarloop

- Granskning av uppspelningsloopen visade att när sista frame nåddes sattes index till `0`. Eftersom LibreWXR-sekvensen innehåller både äldre observationer och framtida nowcast innebar det att uppspelningen hoppade tillbaka till den äldsta sparade historikframen och spelade hela historiken igen.
- Ändrade loopens slutpunkt till `latestObservedFrameIndex`. Efter sista nowcast-framen börjar nästa varv därmed om vid den senaste observerade framen, inte längst bak i historiken. Manuellt vald historik spelas fortfarande framåt; vid sekvensslut återgår loopen till aktuell observation.
- Ingen interpolation eller syntetisk väderdata har lagts till. Frame-cadence och tile fade är oförändrade.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Kodcommit:** `9a4cba92cf54c63c08742086aa4d15f40272cfef`.
- **Tester:** statisk kontroll av övergångsvillkoret och granskning av frame-sortering/observationsindex. GitHub Actions för kodändringen inväntas; ingen fysisk iPhone-testning utförd.
- **Branch:** `feature/frost-notification-audit`; PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** CI XCTest/Release-build och fysisk kontroll av att loopen inte längre gör ett stort tidsmässigt hopp bakåt och att den visuella sekvensen upplevs naturlig.


## 2026-11-30 – Separera radarlager under uppspelning för att eliminera eko

- Användarens iPhone-bild visade att nederbördsfältet rörde sig långsamt och lämnade en synlig eftersläpande skugga.
- Kodgranskningen identifierade att föregående rasterlager låg synligt under nästa frame tills MapLibre nådde idle. Tillsammans med rasterfade kunde två olika observationstidpunkter blandas visuellt.
- Införde separat beteende för uppspelning: föregående lager döljs omedelbart när nästa frame läggs till, men dess källa behålls tillfälligt som rollback. Om nya tiles rapporterar fel tas den felaktiga framen bort och föregående lager görs synligt igen. Vid lyckad frame städas det dolda föregående lagret bort vid idle.
- Rasterfade är nu 0 ms under uppspelning och 250 ms vid vanliga manuella/providerbyten. Ingen syntetisk interpolation eller påhittad nederbördsdata har införts.
- Uppspelningsklockan har kortats från 2,5 till 1,2 sekunder per frame. Frame-advance är fortsatt gated av MapLibre idle, så långsamma tilehämtningar kan fortfarande begränsa faktisk hastighet; inga frames köas i förväg.
- **Berörda filer:** `VADER/RadarMapView.swift`.
- **Kodcommits:** `ebb641b0cf51b4bd55cb054a64526e79bac69024` och `289747f20a6bb1256b1119735e418667f55abc65`.
- **Tester:** statisk kontroll av propflöde, layer visibility, rollback och fade-värden. GitHub Actions för slutlig kodversion inväntas. Ingen lokal Xcode-byggning eller fysisk iPhone-verifiering tillgänglig i denna miljö.
- **Branch:** `feature/frost-notification-audit`; PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** kontrollera CI XCTest/Release-build/IPA-paketering och låt användaren verifiera om ekoeffekten är borta samt om uppspelningen känns jämnare. Faktisk hastighet kan fortfarande bero på nätverk och MapLibre tileladdning.


## 2026-11-30 – Förenklad radarlagerhantering efter CI-kompileringsfel

- CI #1128 på commit `a2329c387ad0004ae9f9bad37bcce264b2c32d32` misslyckades under Swift-kompilering i `VADER/RadarMapView.swift:642`: kompilatorn kunde inte typkontrollera den sammansatta SwiftUI-`body`-uttrycket. XCTest avbröts därför före testkörning; Release-bygge och IPA-paketering hoppades över.
- Loggen visar att felet inträffade i appmålets SwiftCompile när testmålet byggdes. Det finns inget stöd för att beskriva detta som ett misslyckat frosttest.
- Förenklade lösningen genom att ta bort extra playback-state från `RegnvaktMapView`-initialiseringen. Föregående radarlager döljs nu vid varje frame-byte, men behålls som rollback tills nya tiles är klara. Om nya tiles misslyckas återställs föregående lager.
- Rasterfade satt till 0 ms för att förhindra att observationer från olika tidpunkter blandas. Uppspelningsintervallet är fortsatt 1,2 sekunder och frame-advance väntar fortfarande på MapLibre idle.
- **Berörda filer:** `VADER/RadarMapView.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Kodcommits:** `f7df323771d93aad4d37cc99952d5788f1f28899`. Föregående felaktiga version: `a2329c387ad0004ae9f9bad37bcce264b2c32d32`.
- **Tester:** CI #1128 failure med exakt kompilatorfel enligt ovan. Den förenklade versionen är ännu inte byggd/testad; ny CI inväntas. Ingen fysisk iPhone-verifiering.
- **Branch:** `feature/frost-notification-audit`; PR #1 öppen, Draft och ej mergad. Produktionsgren oförändrad.


- **Uppföljande statisk kontroll:** efter förenklingen upptäcktes en kvarvarande coordinator-tilldelning till den borttagna playback-egenskapen i `updateUIView`. Den är borttagen i commit `b351837d22bf29ba1fd3b949a5f06cbb99bdf975` innan den senaste CI-körningen hunnit verifieras. Detta är nu den aktuella källversionen som ska byggas.


## 2026-11-30 – Radarfix verifierad i CI och IPA 1.0.1132

- GitHub Actions #1132, run ID `46397611276`, commit `a952f81c9c72d4c33034e9cb6e9509c9ebb92382`: **completed / success**.
- Samtliga steg godkända: projektgenerering, frost-/risk-XCTest, iOS device Release-build, osignerad IPA-paketering och artifact upload.
- Artifact ID `15368527453`, `Regnvakt-1.0.1132-build-1132.1`, ZIP 4 986 203 byte.
- IPA nedladdad och verifierad: ZIP-integritet OK; bundle ID `app.walnut8211.vadra`, version `1.0.1132`, build `1132.1`, minimum iOS 17.0. IPA är osignerad och saknar provisioningprofil/code signature.
- Slutlig radarkod döljer föregående lager direkt vid frame-byte, behåller föregående källa som rollback vid tilefel och använder rasterfade 0 ms. Uppspelningsklockan är 1,2 sekunder; faktisk frame-advance inväntar MapLibre idle.
- Statisk efterkontroll: inga kvarvarande referenser till den borttagna `radarPlaybackActive`-egenskapen. Kommentarerna vid lagerbytet förtydligas så att de beskriver det faktiska beteendet.
- **Berörda filer:** `VADER/RadarMapView.swift` (kommentarförtydligande), `docs/DEVELOPMENT_LOG.md` (denna verifieringspost).
- **Tester:** CI XCTest och Release-build godkända; IPA-arkiv och metadata kontrollerade. Ingen fysisk iPhone-verifiering av skuggeffekt, tilelatens eller upplevd animationsjämnhet.
- **Branch:** `feature/frost-notification-audit`; PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren oförändrad.
- **Kvarstår:** användartest på signerad iPhone-installation. Testa särskilt om skuggeffekten är borta och om uppspelningen känns jämn; nätverkslatens kan fortfarande begränsa takten.


## 2026-11-30 – Atomärt byte av radarramar utan tomma mellanrum

- Användarens skärminspelning av version 1.0.1133 visar tydliga tomma radaravbrott vid cirka 12 och 16 sekunder.
- Kodgranskning kopplade avbrotten till att föregående rasterlager dolts omedelbart när nästa frame lades till, innan nya tiles säkert var synliga.
- Ändrade lagerbytet till staged hand-off: föregående bild hålls synlig medan nästa lager laddas. Det nya lagret är aktivt för tilehämtning men har 0 i rasteropacitet. När MapLibre når idle utan registrerat tilefel görs den nya framen synlig och föregående lager tas bort. Vid tilefel tas den nya framen bort och föregående bild lämnas kvar.
- Rasterfade är fortsatt 0 ms för att undvika att två olika observationstidpunkter blandas. Ingen interpolerad nederbördsdata har lagts till.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Kodcommits:** `608f2b5fe9383a5f0da737338928f39501765f8d` (staged hand-off) och `8b0bde95502c6fb5fd1cf5bf301bb78dda76f9ee` (transparent men aktivt tilelager för att MapLibre ska begära tiles).
- **Tester:** kodändringen inväntar GitHub Actions XCTest och iOS Release-build. Statisk kontroll av ändrade övergångsvillkor genomförd. Ingen fysisk iPhone-verifiering ännu.
- **Branch:** `feature/frost-notification-audit`; PR #1 fortsatt Draft och ej mergad. Produktionsgren orörd.
- **Kvarstår:** verifiera CI och testa på fysisk iPhone att kartan inte blir tom under frame-byte, att tilefel behåller föregående bild och att ekoeffekten inte återkommer.

## 2026-11-30 – Behåll föregående radarbild synlig under tilehämtning

- Användarens inspelning från Regnvakt 1.0.1136 (11,5 sekunder) visar återkommande tomma kartsteg mellan synliga nederbördsbilder under tidslinjeuppspelning.
- Efterkontroll av den aktuella koden visade att `applyRadarIfReady()` fortfarande satte föregående radarlagers `isVisible = false` direkt när nästa frame skapades. Det motsade avsikten i den tidigare staged hand-off-lösningen: det nya lagret hade samtidigt opacitet 0 medan tiles hämtades. Därför blev kartan tom tills nya tiles nådde idle.
- Tog bort den omedelbara döljningen. Föregående lyckade radarbild ligger nu kvar synlig under tilehämtningen; när inkommande källa når idle utan registrerat tilefel visas den nya bilden och föregående lager tas bort. Vid tilefel ska den gamla bilden fortsätta visas.
- **Berörda filer:** `VADER/RadarMapView.swift`, `docs/DEVELOPMENT_LOG.md`.
- **Tester:** statisk kontroll av lagerlivscykeln; GitHub Actions XCTest, Release-build och IPA-paketering återstår för denna commit. Fysisk iPhone-verifiering krävs efter installation.
- **Git:** kodcommit `77335012b6d136b6e76055eeec200ccc92f6d9c5`; dokumentationscommit inväntar skrivning. Gren `feature/frost-notification-audit`; PR #1 fortsatt Draft och ej mergad.
- **Kvarstår:** verifiera att varje tidssteg antingen behåller föregående radarbild eller byter till den nya utan tomt mellanrum, samt att felaktiga tiles inte ersätter senast lyckade frame.


## 2026-11-30 – Temperaturkarta och tätare vindfält

- Ersätter kartans tidigare knapp för nederbördsprognos med ett separat temperaturvisningsläge. Nederbördstypen finns kvar som ett eget lager med namnet **Nederbörd**; den befintliga regnradarn är oförändrad.
- Temperaturfältet hämtar aktuell temperatur på 2 meters höjd från Open-Meteo för samma geografiska 9×9-punktnät som vindfältet. Ett interpolerat färgfält ritas över kartan med en legend från kalla till varma temperaturer. Temperaturvärdet vid kartans mittpunkt visas i detaljrutan.
- Temperaturfältet använder samma projektion och kartområdesuppdatering som vindlagret. När kartan flyttas eller zoomas hämtas nya modellvärden genom den befintliga avdebouncerade uppdateringen.
- Vindvisualiseringen har fått fler partiklar (64 → 150), längre beräknade partikelbanor (28 → 38 steg) och längre synlig svans (16 → 24 punkter) för ett tätare och mer sammanhängande flöde i riktning mot Earth Nullschool-referensen. Vindens underliggande värden och riktning kommer fortsatt från Open-Meteo.
- **Berörd fil:** `VADER/RadarMapView.swift`.
- **Tester:** statisk kontroll av ändrade vyer och modellfält genomförd. GitHub Actions XCTest, Release-build och IPA-paketering inväntar CI. Ingen fysisk iPhone-verifiering ännu.
- **Git:** `feature/frost-notification-audit`; PR #1 fortsatt Draft, öppen och ej mergad. Produktionsgren orörd.
- **Kvarstår:** verifiera temperaturfältets visuella kontinuitet, vindanimationens prestanda och kartuppdatering vid panorering/zoom på fysisk iPhone. Temperaturfärgerna är interpolation mellan modellpunkter, inte en högupplöst observationskarta.


## 2026-11-30 – Ta bort nederbördsvyer och täta vindfältets rendering

- Användarens iPhone-inspelning visade att kartan fortfarande exponerade både Regn/radar och Nederbörd som valbara lägen, trots beslutet att ersätta nederbördsvisningen med temperatur.
- Tog bort knappen för nederbördstyp och regnknappen från kartans lagergrid. Kartan startar nu i temperaturvyn; radarbild och radar-tiles skickas inte längre in i kartvyn. Radartidslinjen visas endast när radar uttryckligen är aktiv, vilket inte längre exponeras av lagerknapparna.
- Ökade vindfältets interpolationsnät från 12×10 till 48×36 celler, partikelantalet från 150 till 360, integreringsbanan från 38 till 64 steg och synlig svans från 24 till 44 punkter.
- **Viktig avgränsning:** detta är en förbättring av renderingstätheten, inte ännu en fullständig Earth Nullschool-likvärdig global atmosfärsmodell. Indata kommer fortfarande från Open-Meteos 9×9 lokala modellpunkter. Visuell jämförelse, rörelse och prestanda måste verifieras på iPhone innan effekten kan beskrivas som färdig.
- **Berörd fil:** `VADER/RadarMapView.swift`. Denna dokumentationspost uppdaterar `docs/DEVELOPMENT_LOG.md`.
- **Tester:** ingen ny CI-körning har ännu verifierats för dessa ändringar. XCTest, Release-build och IPA-paketering inväntar GitHub Actions. Fysisk iPhone-verifiering återstår.
- **Git:** gren `feature/frost-notification-audit`; PR #1 ska fortsatt vara Draft och ej mergad. Produktionsgren orörd.
- **Kvarstår:** kontrollera att ingen nederbörds-/radarväljare återstår i kartvyn, att temperatur är standardläget, att vindfältet följer lokala vektorer utan rutnätskänsla och att 360 partiklar/48×36 interpolering håller acceptabel bildfrekvens. För att närma sig Earth Nullschool ytterligare krävs tätare och mer konsekventa vindvektordata, inte bara fler renderingspunkter.


## 2026-11-30 – Förfining av temperaturfält och vindspår

- Användarverifiering av Regnvakt 1.0.1144 visade att nederbörden var borttagen, men temperaturfältet hade fortfarande tydliga block/rutnätskanter och vindspåren upplevdes som raka och mekaniska.
- Temperaturfältets renderingsupplösning höjdes från 26×20 till 120×90 celler och färgopaciteten sänktes från 0,47 till 0,34 för att minska synliga cellgränser och ge ett mjukare uttryck.
- Vindvisualiseringens täthet justerades ned något (360 till 300 partiklar), spårlängden minskades från 44 till 36 punkter och den breda halo-linjen gjordes smalare (2,8 till 1,8 pt) för att minska intrycket av parallella streck.
- Ingen vindriktning har manipulerats; kurvaturen begränsas av de faktiska Open-Meteo-vektorerna och deras 9×9 modellunderlag. Mer organisk strömning kräver bättre vindfältdata eller en annan validerad interpoleringsmodell, inte påhittad turbulens.
- Ändrad fil: `VADER/RadarMapView.swift`; dokumentation: `docs/DEVELOPMENT_LOG.md`.
- Teststatus: ändringarna är committade men ännu inte byggda i CI. Enhetsbygge och frosttester inväntas. Ny IPA är inte tillgänglig ännu.


## 2026-11-30 – Återinförd regnradar och förbättrad kartläsbarhet

- Återinförde regnradarn som ett separat, uttryckligt kartläge bredvid Vind och Temperatur. Radarbild/tiles kopplas nu åter till MapLibre när regn väljs; vind- och temperaturöverlagren stängs av så att lagren inte blandas.
- Temperaturfältet använder nu kontinuerlig färginterpolering mellan temperaturstopp, högre renderingsupplösning (180×135) och lägre opacitet (0,22) för att minska rutnätskänslan och låta baskartan synas igenom.
- Aktiverade MapLibre:s inbyggda användarposition så att enhetens faktiska position kan visas separat från den valda ortens markör. Lade till en knapp för att centrera kartan på enhetens position; om position saknas/inte är tillgänglig behålls vald ort som säker reserv.
- Berörd fil: `VADER/RadarMapView.swift`.
- Kodcommit: `1415e43fbb9a4ff1227c2e4d072258f04c50fc80`.
- Validering återstår: GitHub Actions XCTest, iOS Release-bygge och IPA-paketering. På fysisk iPhone måste platsbehörighet godkännas för att den verkliga GPS-positionen ska visas. Kontrollera även att vald radarkälla levererar tiles i det aktuella kartområdet och att temperaturfältets högre upplösning håller stabil bildfrekvens.
- PR #1 ska fortsatt vara Draft och inte mergas före verifiering på enheten.


- Uppföljande vindförbättring: ökade Open-Meteo:s faktiska provpunkter från 9×9 till 11×11 och renderingsfältet från 48×36 till 64×48. Vindriktning och hastighet hämtas fortsatt från modellen; ingen syntetisk turbulens eller påhittad vind har lagts till.
- Uppdateringsknappen följer nu valt lager och hämtar vind-/temperaturdata när något av dessa lägen visas, annars uppdateras radarn.
- Senaste kodcommits: `65979b1879a12c579db297fd45a7e2c403f924b1` och `ae50fb0e937b5df8d83b699d8ea71cf67c152351`.


## 2026-11-30 – tydlig radarfärskhet och skydd mot gamla observationer

### Bakgrund och verifiering
- Användarens iPhone-bild visade en LibreWXR-observation från 20:40 vid lokal tid 20:49, alltså cirka 9 minuter gammal. Det ligger inom LibreWXR:s dokumenterade 10-minuterskadens och är inte i sig bevis på felaktig radardata.
- LibreWXR dokumenterar 10-minutersobservationer, normalt 12 historiska ramar (2 timmar) och valfri nowcast upp till 60 minuter. Hälsokontrollen för den publika instansen rapporterade under granskningen 12 tillgängliga ramar och en senaste observationsålder på cirka 617 sekunder.
- SMHI anger att deras radarkompositer bygger på de 12 svenska väderradaranläggningarna och att nya bilder produceras var femte minut. Den äldre QCOMP-PNG-vägen i appen har tidigare gett HTTP 401 på iPhone. Den publika SMHI-katalog som kunde verifieras under granskningen exponerade BALTRAD HDF5-filer; en direkt kompatibel, åtkomlig SMHI-bildkälla för appens befintliga MapLibre-flöde är därför inte verifierad.
- Vi växlar inte till en obekräftad SMHI-URL och riskerar inte att göra radarn blank. LibreWXR behålls som primär källa och RainViewer som oberoende reserv tills SMHI:s aktuella öppna format kan läsas och valideras på enheten.

### Kodändring
- Lade till en gemensam färskhetskontroll för senaste observerade radarram i LibreWXR och RainViewer.
- En källa godkänns inte som aktuell om senaste observationen är äldre än 20 minuter. Nowcast-ramar påverkar inte färskhetsbedömningen.
- Om LibreWXR är för gammal/felaktig provas RainViewer; om även reservkällan är för gammal visas ett begripligt fel i stället för att gammal radar kallas aktuell.
- Tidslinjen visar nu vald rams klockslag, källa och ålder. Historiska ramar blir orange/röda efter ålder; framtida ramar märks som prognos.
- Kartuttributeringen länkar till den aktiva leverantören, inte en fast RainViewer-länk.
- Berörd fil: `VADER/RadarMapView.swift`.

### Källor granskade
- SMHI nederbörd/radar: https://www.smhi.se/data/nederbord-och-fuktighet/nederbord
- SMHI radarfilkatalog: https://data-download.smhi.se/data/meteorology/radar/
- LibreWXR web integration guide: https://librewxr.net/docs/doc-viewer?doc=web-integration-guide
- LibreWXR health: https://api.librewxr.net/health

### Verifiering
- Kodändringen är committad på `feature/frost-notification-audit`.
- XCTest, iOS Release-bygge och IPA-paketering måste verifieras i ny GitHub Actions-körning.
- Fysisk iPhone-verifiering krävs för faktisk tile-ålder, leverantörsreserv och att gammal data inte visas som live.
- PR #1 hålls fortsatt Draft och mergas inte före verifiering.


## 2026-11-30 – SMHI QCOMP återinförd som primär radarkälla

### Korrigering efter kontroll av SMHI:s aktuella katalog
- En ny direktgranskning av den levande katalogen `https://data-download.smhi.se/data/meteorology/radar/` visar att både QCOMP-HDF5 och QCOMP-PNG faktiskt publiceras löpande. De senaste PNG-filerna i katalogen hade femminutersstämplar och uppdateringstider samma kväll 2026-11-30.
- SMHI:s README bekräftar att PNG och HDF5 är officiella format, att QCOMP är kvalitetsbaserad kompositering, att produkten innehåller de 12 svenska radaranläggningarna och genereras var femte minut, med sex timmars filretention.
- Den tidigare anteckningen om att ingen kompatibel SMHI-PNG fanns i katalogen var felaktig. Det tidigare HTTP 401-felet har inte reproducerats i denna nya kataloggranskning; det är därför inte tillräckligt skäl att helt hoppa över SMHI.

### Implementerat
- `loadFrames` provar nu SMHI QCOMP PNG först och använder den befintliga SWEREF99-georefererade bildöverlagringen.
- SMHI-källan väljs först efter att aktuell fil har hämtats och avkodats som en riktig PNG-bild.
- Om SMHI misslyckas eller är för gammal provas LibreWXR, därefter RainViewer. Båda externa tilekällorna måste klara faktisk tile-validering.
- SMHI-bildbegäran skickar nu samma tydliga User-Agent som katalogbegäran.
- Kartuttributeringen visar SMHI när den officiella SMHI-bilden används.
- Felöversättningen bevarar nu HTTP-status och felbeskrivning från SMHI i stället för att dölja dem bakom ett generiskt parse-fel.

### Källor
- SMHI radar README: https://data-download.smhi.se/data/example_files/meteorology/radar/Filecontent_README
- Levande SMHI radarkatalog: https://data-download.smhi.se/data/meteorology/radar/

### Verifiering
- Kodändringarna är committade på `feature/frost-notification-audit`.
- Ny GitHub Actions-körning ska verifiera enhetstester, Release-bygge och IPA-paketering.
- Att SMHI:s katalog listar färska PNG-filer bekräftar inte ensamt att appens iPhone-klient kan hämta dem; det måste bekräftas av körning och fysisk enhet.
- PR #1 är fortsatt Draft och mergas inte före verifiering.
