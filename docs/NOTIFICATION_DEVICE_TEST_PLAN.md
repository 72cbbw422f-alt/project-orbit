# Regnvakt – manuell verifieringsplan för notiser på iPhone

Status: testplan, ännu inte genomförd på fysisk enhet. Den här planen kompletterar CI #1060; den ersätter inte enhetstestning.

## Förutsättningar

- Installera en signerad build som innehåller kodcommit `de4a1d8ca923650c8ff8e6eaf6cdcbb905369a5d` eller en senare verifierad commit.
- Kontrollera i appen att version/build motsvarar den installerade artefakten.
- Tillåt notiser i iOS och kontrollera att Regnvakt har tillåtelse för notiser och ljud enligt testets syfte.
- Lägg till minst två sparade platser med tydligt olika namn och koordinater.
- Aktivera vanliga vädervakter för båda platserna. Kontrollera att prognoser hämtats och att appens notisdiagnostik visar schemalagda vädernotiser.
- Dokumentera iPhone-modell, iOS-version, appversion/build, tidpunkt och skärmbilder för varje test. Dölj personliga koordinater innan loggar delas.

## Testmatris

| ID | Scenario | Genomförande | Godkänt resultat |
|---|---|---|---|
| N01 | Notis när appen är i förgrunden | Låt en vanlig prognosnotis trigga medan appen visas. | Vanliga rutinnotiser stör inte med banner/ljud; säkerhetskritiska notiser följer sin särskilda presentation. |
| N02 | Notis i bakgrunden | Gå till hemskärmen utan att tvångsavsluta appen och invänta en schemalagd lokal notis. | iOS visar notisen vid dess schemalagda tid. |
| N03 | Notis efter tvångsavslut | Schemalägg en framtida lokal notis, tvångsavsluta sedan appen och invänta tiden. | En redan accepterad lokal notis visas. Detta testar inte att BGAppRefresh körs efter tvångsavslut. |
| N04 | Rätt plats från notis | Skapa/framkalla testnotiser för två olika platser. Tryck på notisen för plats B. | Appen öppnar vädervyn med plats B och dess koordinater, inte favoritplatsen. Upprepa för plats A. |
| N05 | Kallstart från notis | Tvångsavsluta appen, tryck på en väntande notis och låt appen starta. | Notisens destination överlever uppstarten och rätt plats öppnas när SwiftUI-vyn är redo. |
| N06 | Snabba upprepade klick | Tryck på en notis och kontrollera sedan att appen inte återgår till en gammal väntande destination vid nästa visning. | Ingen gammal route återspelas efter att den konsumerats. |
| N07 | Deduplicering | Låt appen uppdatera samma prognos flera gånger utan att händelsens identifierare ändras. | Samma händelse ger inte flera identiska väntande notiser. |
| N08 | Avstängd vakt | Stäng av en enskild vakt och invänta/uppdatera prognosen. | Den avstängda vakten skapar inga nya notiser. Andra aktiva vakter fortsätter. |
| N09 | Borttagen plats | Ta bort en bevakad plats medan den har väntande notiser. | Väntande forecast-notiser för den borttagna platsen tas bort och återskapas inte vid nästa avstämning. |
| N10 | SMHI isolering | Om SMHI-notiser finns i iOS-kön, uppdatera vanliga vädervakter och kontrollera därefter kön igen. | Vanlig forecast-reconciliation tar inte bort `smhi.*`-notiser. |
| N11 | Nekad behörighet | Stäng av notisbehörighet i iOS, öppna appens notisinställningar och uppdatera status. | Appen visar att behörighet saknas; den rapporterar inte att notiser är schemalagda när de inte är det. |
| N12 | Bakgrundsuppdatering | Aktivera bakgrundsuppdatering i iOS, använd appen normalt och kontrollera diagnostiken efter att iOS eventuellt kört uppgiften. | Om iOS kör uppgiften visas start/slut och uppdateringsutfall. Frånvaro av körning är inte ensam ett kodfel eftersom iOS styr schemaläggningen. |

## Testprotokoll

För varje ID, anteckna:

- Resultat: Godkänd / Underkänd / Ej genomförd.
- Datum och lokal tid.
- Appversion/build och iOS-version.
- Förväntat respektive faktiskt beteende.
- Relevanta skärmbilder och diagnostik.
- Om felet kan upprepas och exakta reproduktionssteg.

## Viktiga tolkningar

- Lokala notiser som redan accepterats av iOS kan levereras även när appen inte körs. Det är skilt från att appens bakgrundsuppgift hämtar en ny prognos.
- `BGAppRefreshTask` är best-effort och schemaläggs av iOS. Appen kan inte garantera körning vid en viss tid eller efter att användaren tvångsavslutat appen.
- CI/XCTest och en lyckad IPA-paketering bevisar inte APNs-/iOS-leverans, bakgrundskörning eller kallstartsflöde på en fysisk iPhone.
- Markera inte notiskedjan som färdig förrän relevanta testfall har genomförts och resultaten dokumenterats.
