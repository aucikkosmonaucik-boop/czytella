import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/cookie_consent_service.dart';

enum LegalDocumentType {
  privacyPolicy,
  terms,
  cookies,
}

class LegalInfoDialog extends StatelessWidget {
  final LegalDocumentType initialTab;

  const LegalInfoDialog({
    super.key,
    required this.initialTab,
  });

  static Future<void> show(
    BuildContext context, {
    required LegalDocumentType document,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => LegalInfoDialog(initialTab: document),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return DefaultTabController(
      length: 3,
      initialIndex: initialTab.index,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 720,
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF141914)
                      : const Color(0xFF1E5128),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.gavel_rounded,
                          color: Color(0xFFFFC107),
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Informacje prawne – Czytella.pl',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'Polityka prywatności, Regulamin serwisu oraz Cookies',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      indicatorColor: Color(0xFFFFC107),
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white70,
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      tabs: [
                        Tab(text: 'Polityka prywatności'),
                        Tab(text: 'Regulamin'),
                        Tab(text: 'Cookies'),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _DocumentScrollView(
                      text: _privacyPolicyText,
                      isDark: isDark,
                    ),
                    _DocumentScrollView(
                      text: _termsText,
                      isDark: isDark,
                    ),
                    _DocumentScrollView(
                      text: _cookiesText,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (kIsWeb) ...[
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          CookieConsentService.instance.reopenBanner();
                        },
                        icon: const Icon(Icons.cookie_outlined, size: 17),
                        label: const Text('Ustawienia cookies'),
                      ),
                      const Spacer(),
                    ],
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF4CAF50)
                            : const Color(0xFF1E5128),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Zamknij'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentScrollView extends StatelessWidget {
  final String text;
  final bool isDark;

  const _DocumentScrollView({
    required this.text,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final blocks = text.trim().split('\n\n');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < blocks.length; i++) ...[
              _buildBlock(blocks[i], isDark: isDark),
              if (i < blocks.length - 1) const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBlock(String block, {required bool isDark}) {
    final lines = block.split('\n');
    final firstLine = lines.first.trim();
    final isMainTitle = firstLine == firstLine.toUpperCase() &&
        firstLine.length > 6 &&
        !firstLine.startsWith('NIP:') &&
        !firstLine.startsWith('REGON:');
    final isSectionHeading = firstLine.startsWith('§ ');

    if (isMainTitle && lines.length == 1) {
      return Text(
        firstLine,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: isDark ? Colors.white : const Color(0xFF1E5128),
          height: 1.4,
        ),
      );
    }

    if (isSectionHeading) {
      final rest = lines.skip(1).join('\n');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            firstLine,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: isDark ? const Color(0xFF81C784) : const Color(0xFF1E5128),
              height: 1.4,
            ),
          ),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              rest,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white.withOpacity(0.88) : Colors.black87,
                height: 1.55,
              ),
            ),
          ],
        ],
      );
    }

    return Text(
      block,
      style: TextStyle(
        fontSize: 13,
        color: isDark ? Colors.white.withOpacity(0.88) : Colors.black87,
        height: 1.55,
      ),
    );
  }
}

const String _termsText = '''
REGULAMIN SERWISU INTERNETOWEGO CZYTELLA.PL

Data obowiązywania: [wpisać datę]

§ 1. Postanowienia ogólne
Niniejszy Regulamin określa zasady korzystania z serwisu internetowego Czytella.pl, dostępnego pod adresem https://Czytella.pl, zwanego dalej „Serwisem”.
Właścicielem i administratorem Serwisu jest:
Nazwa firmy: Czytella.pl
Forma prawna: Jednoosobowa działalność gospodarcza
Adres siedziby: [adres]
NIP:89031012873
REGON: [REGON]
Adres e-mail: konrad.grabarek@yahoo.com
Telefon: +48 888 992 534

zwany dalej „Administratorem” lub „Operatorem”.

Czytella.pl jest internetową platformą handlową typu marketplace, umożliwiającą użytkownikom publikowanie ogłoszeń, wystawianie produktów na sprzedaż, kupowanie produktów oraz kontaktowanie się ze sobą w celu zawierania transakcji.
Serwis umożliwia sprzedaż zarówno osobom fizycznym nieprowadzącym działalności gospodarczej, jak i przedsiębiorcom.
Administrator nie jest stroną umów sprzedaży zawieranych pomiędzy użytkownikami, chyba że wyraźnie wskazano inaczej.
Umowa sprzedaży produktu zawierana jest bezpośrednio pomiędzy sprzedającym a kupującym.
Administrator zapewnia infrastrukturę techniczną umożliwiającą publikowanie ofert, komunikację, składanie zamówień, obsługę płatności i organizację dostawy.
Korzystanie z Serwisu oznacza akceptację niniejszego Regulaminu.

§ 2. Definicje
Na potrzeby Regulaminu przyjmuje się następujące definicje:

Serwis – portal internetowy Czytella.pl.
Administrator – podmiot prowadzący Serwis.
Użytkownik – każda osoba korzystająca z Serwisu.
Konto – indywidualny profil Użytkownika utworzony w Serwisie.
Kupujący – Użytkownik dokonujący zakupu produktu za pośrednictwem Serwisu.
Sprzedający – Użytkownik publikujący ofertę i oferujący produkty do sprzedaży.
Sprzedawca prywatny – osoba fizyczna dokonująca sprzedaży poza zakresem działalności gospodarczej.
Sprzedawca profesjonalny – przedsiębiorca oferujący produkty w ramach prowadzonej działalności gospodarczej.
Oferta – ogłoszenie dotyczące produktu przeznaczonego do sprzedaży.
Produkt – rzecz ruchoma oferowana do sprzedaży za pośrednictwem Serwisu.
Transakcja – umowa sprzedaży zawierana pomiędzy Kupującym i Sprzedającym.
Prowizja – wynagrodzenie Administratora za korzystanie z usług pośrednictwa i infrastruktury transakcyjnej Serwisu.
Stripe – zewnętrzny operator płatności obsługujący płatności elektroniczne.
InPost – zewnętrzny operator usług kurierskich i logistycznych.
Regulamin – niniejszy dokument.

§ 3. Zasady korzystania z Serwisu
Korzystanie z podstawowych funkcjonalności Serwisu wymaga utworzenia Konta, jeżeli dana funkcjonalność nie została udostępniona bez rejestracji.
Konto może utworzyć osoba fizyczna posiadająca pełną zdolność do czynności prawnych oraz przedsiębiorca działający przez uprawnionego przedstawiciela.
Osoby niepełnoletnie mogą korzystać z Serwisu wyłącznie w zakresie dopuszczonym przez obowiązujące przepisy prawa i za zgodą przedstawiciela ustawowego, jeżeli jest ona wymagana.
Podczas rejestracji Użytkownik zobowiązany jest podać prawdziwe i aktualne dane.
Każdy Użytkownik zobowiązany jest do: a) korzystania z Serwisu zgodnie z prawem i dobrymi obyczajami; b) niepublikowania treści niezgodnych z prawem; c) niepodejmowania działań naruszających bezpieczeństwo Serwisu; d) niepodszywania się pod inne osoby lub podmioty; e) niepodejmowania prób oszustwa lub wyłudzenia; f) przestrzegania praw innych Użytkowników.
Użytkownik odpowiada za bezpieczeństwo swoich danych logowania.
Zabronione jest wykorzystywanie Serwisu do działań niezgodnych z jego przeznaczeniem.

§ 4. Sprzedający i publikowanie ofert
Sprzedającym może być zarówno osoba prywatna, jak i przedsiębiorca.
Sprzedający odpowiada za prawdziwość, kompletność i aktualność informacji zamieszczonych w swojej ofercie.
Każda oferta powinna zawierać w szczególności: a) nazwę produktu; b) opis produktu; c) cenę brutto lub informację o właściwym sposobie opodatkowania, zależnie od statusu Sprzedającego; d) aktualne zdjęcia, jeżeli są wymagane przez funkcjonalność Serwisu; e) informację o stanie produktu; f) dane dotyczące dostępności produktu; g) informacje o kosztach i sposobie dostawy.
Sprzedający zobowiązuje się oferować wyłącznie produkty, którymi może legalnie rozporządzać.
Sprzedający ponosi odpowiedzialność za zgodność produktu z opisem, jego legalne pochodzenie oraz prawidłowe wykonanie umowy sprzedaży.
Sprzedający zobowiązany jest do niezwłocznego aktualizowania ofert, w szczególności po sprzedaży produktu.
Administrator może usunąć, ukryć lub zablokować ofertę, która narusza przepisy prawa, Regulamin lub prawa osób trzecich.
Przedsiębiorca zobowiązany jest do podania informacji wymaganych przepisami prawa, w tym danych identyfikujących jego działalność oraz informacji o prawach konsumenta.
Sprzedający prywatny zobowiązany jest oznaczyć swój status jako osoby nieprowadzącej działalności gospodarczej w odniesieniu do danej oferty.
Sprzedający nie może publikować ofert produktów zakazanych przez prawo lub niedopuszczonych do obrotu.

§ 5. Zawieranie transakcji
Kupujący może dokonać zakupu poprzez funkcjonalność zakupową udostępnioną w Serwisie.
Przed złożeniem zamówienia Kupujący otrzymuje informacje o: a) produkcie; b) cenie; c) kosztach dostawy; d) sposobie płatności; e) danych Sprzedającego; f) łącznej kwocie do zapłaty.
Umowa sprzedaży zostaje zawarta pomiędzy Kupującym a Sprzedającym zgodnie z komunikatami i procedurą zakupową udostępnioną w Serwisie.
Administrator nie staje się właścicielem produktów oferowanych przez Sprzedających.
Sprzedający zobowiązuje się do realizacji zamówienia zgodnie z warunkami przedstawionymi w ofercie.
Kupujący zobowiązuje się do zapłaty ceny oraz kosztów dostawy.
Administrator nie gwarantuje zawarcia transakcji ani dostępności konkretnego produktu.
Wszelkie ustalenia dotyczące sprzedaży, które nie zostały określone w Regulaminie, wynikają z umowy zawartej bezpośrednio pomiędzy Kupującym a Sprzedającym, z uwzględnieniem bezwzględnie obowiązujących przepisów prawa.

§ 6. Płatności – Stripe
Płatności za zamówienia realizowane są za pośrednictwem zewnętrznego operatora płatności Stripe.
Dostępne metody płatności zależą od aktualnej oferty operatora Stripe oraz konfiguracji Serwisu.
Obsługa płatności może odbywać się z wykorzystaniem rozwiązania Stripe Connect, umożliwiającego obsługę rozliczeń pomiędzy platformą, Sprzedającymi i Kupującymi.
Użytkownik może zostać zobowiązany do zaakceptowania regulaminów i warunków operatora Stripe.
Dane kart płatniczych są obsługiwane przez Stripe zgodnie z zasadami bezpieczeństwa operatora.
Administrator nie przechowuje pełnych danych kart płatniczych Użytkowników.
Prawidłowe opłacenie zamówienia jest warunkiem rozpoczęcia jego realizacji, z zastrzeżeniem wyjątków przewidzianych przez operatora płatności.
Administrator nie ponosi odpowiedzialności za awarie systemów płatniczych Stripe, z zastrzeżeniem odpowiedzialności wynikającej z bezwzględnie obowiązujących przepisów prawa oraz własnych obowiązków Administratora.
Zwroty środków realizowane są odpowiednią metodą płatności, z uwzględnieniem zasad Stripe i obowiązujących przepisów prawa.
W przypadku nieudanej płatności zamówienie może zostać anulowane.

§ 7. Prowizje i wynagrodzenie Czytella.pl
Administrator pobiera prowizję w wysokości 5% wartości sprzedanego produktu.
Prowizja jest naliczana od ceny produktu uzgodnionej pomiędzy Kupującym a Sprzedającym, bez kosztów dostawy, o ile Serwis nie informuje wyraźnie inaczej przed zawarciem transakcji.
Prowizja jest pobierana od Sprzedającego i potrącana z kwoty należnej Sprzedającemu w ramach rozliczenia transakcji.
Przykład naliczenia prowizji:
Cena produktu: 100,00 zł.
Prowizja Czytella.pl: 5,00 zł.
Kwota dla Sprzedającego: 95,00 zł, przed ewentualnymi innymi opłatami.
Prowizja jest należna Administratorowi za obsługę transakcji przeprowadzonej za pośrednictwem Serwisu.
Koszty operatora płatności Stripe oraz koszty usług dodatkowych mogą być rozliczane odrębnie zgodnie z zasadami przedstawionymi Sprzedającemu.
Koszty dostawy nie stanowią podstawy naliczania prowizji, chyba że przed zakupem wyraźnie określono inaczej.
W przypadku anulowania transakcji i zwrotu płatności prowizja dotycząca tej transakcji podlega odpowiedniemu rozliczeniu lub zwrotowi, z uwzględnieniem faktycznie poniesionych kosztów zewnętrznych i obowiązujących przepisów.
Administrator zastrzega sobie prawo do zmiany wysokości prowizji z zachowaniem zasad informowania Użytkowników określonych w Regulaminie.
Zmiany prowizji nie wpływają na transakcje zawarte przed datą wejścia w życie zmiany.

§ 8. Dostawa – InPost
Dostawa produktów może być realizowana za pośrednictwem InPost.
Dostępne metody dostawy zależą od konfiguracji Serwisu oraz aktualnej oferty InPost.
Kupujący wybiera jedną z dostępnych metod dostawy podczas składania zamówienia.
Sprzedający zobowiązany jest do prawidłowego przygotowania, zapakowania i przekazania przesyłki do przewoźnika.
Sprzedający odpowiada za prawidłowe oznaczenie przesyłki i podanie danych niezbędnych do jej nadania.
Kupujący zobowiązany jest do podania prawidłowych danych adresowych lub prawidłowego punktu odbioru.
Informacje o statusie przesyłki mogą być udostępniane Użytkownikom za pośrednictwem Serwisu.
Administrator nie jest przewoźnikiem i nie świadczy samodzielnie usług transportowych.
Zasady odpowiedzialności za przesyłkę, jej zaginięcie, uszkodzenie lub opóźnienie określają obowiązujące przepisy prawa oraz warunki przewoźnika.
W przypadku problemów z dostawą Użytkownik powinien zgłosić problem Sprzedającemu oraz, gdy jest to wymagane, przewoźnikowi.
W przypadku sprzedaży konsumenckiej Sprzedający będący przedsiębiorcą ponosi odpowiedzialność wobec konsumenta za dostarczenie produktu zgodnie z przepisami prawa.

§ 9. Obowiązki Sprzedających i odpowiedzialność za produkty
Sprzedający ponosi odpowiedzialność za oferowany produkt, jego opis, stan, jakość, legalność i zgodność z umową.
Sprzedający zobowiązany jest do przekazania Kupującemu produktu zgodnego z ofertą.
Sprzedający nie może oferować produktów: a) pochodzących z przestępstwa; b) podrobionych lub naruszających prawa własności intelektualnej; c) których sprzedaż jest zakazana przez prawo; d) niebezpiecznych lub niedopuszczonych do obrotu; e) których oferowanie narusza prawa osób trzecich.
Sprzedający odpowiada za prawidłowe przedstawienie stanu produktu, w tym za ujawnienie wad i uszkodzeń.
Sprzedający będący przedsiębiorcą zobowiązany jest do przestrzegania przepisów dotyczących bezpieczeństwa produktów, ochrony konsumentów i obowiązków informacyjnych.
Sprzedający prywatny odpowiada za wady produktu na zasadach określonych w Kodeksie cywilnym. W relacjach pomiędzy osobami prywatnymi rękojmia może być ograniczona lub wyłączona w granicach dopuszczonych prawem.
Administrator nie odpowiada za jakość produktów ani za niewykonanie umowy przez Sprzedającego, z zastrzeżeniem własnych obowiązków ustawowych i odpowiedzialności za usługi świadczone przez Administratora.

§ 10. Zwroty, reklamacje i odstąpienie od umowy
Zasady zwrotów i reklamacji zależą od statusu Sprzedającego oraz rodzaju zawartej transakcji.
W przypadku zakupu od przedsiębiorcy Kupującemu będącemu konsumentem przysługują prawa wynikające z obowiązujących przepisów o ochronie konsumentów.
Konsument zawierający umowę na odległość z przedsiębiorcą ma co do zasady prawo odstąpić od umowy w terminie 14 dni bez podawania przyczyny, z uwzględnieniem wyjątków ustawowych.
Oświadczenie o odstąpieniu od umowy należy skierować do Sprzedającego będącego stroną umowy sprzedaży.
Zwrot produktu powinien nastąpić zgodnie z obowiązującymi przepisami prawa.
Koszt bezpośredniego odesłania produktu w przypadku odstąpienia od umowy ponosi konsument, chyba że Sprzedający zgodził się go ponieść lub nie poinformował konsumenta o obowiązku poniesienia tych kosztów.
W przypadku zakupu od osoby prywatnej prawo do odstąpienia od umowy na podstawie przepisów konsumenckich dotyczących umów na odległość co do zasady nie przysługuje.
Nie wyłącza to uprawnień wynikających z Kodeksu cywilnego.
W przypadku zakupu od przedsiębiorcy reklamacje dotyczące niezgodności towaru z umową należy kierować do Sprzedającego.
Sprzedający będący przedsiębiorcą odpowiada wobec konsumenta za niezgodność towaru z umową na zasadach określonych w ustawie o prawach konsumenta.
Administrator może udostępniać Kupującym narzędzia do zgłaszania problemów z zamówieniem, reklamacji i sporów.
Administrator nie zastępuje Sprzedającego w ustawowej odpowiedzialności za sprzedany produkt.
Zgłoszenie reklamacji do Administratora nie pozbawia Kupującego możliwości dochodzenia roszczeń bezpośrednio od Sprzedającego.
W przypadku zwrotu środków za transakcję Administrator może dokonać odpowiedniego rozliczenia prowizji.

§ 11. Niedozwolone działania
Zabrania się wykorzystywania Serwisu do: a) publikowania fałszywych ofert; b) sprzedaży produktów nielegalnych; c) handlu produktami podrobionymi; d) oszustw i wyłudzeń; e) naruszania praw autorskich i znaków towarowych; f) publikowania treści obraźliwych, dyskryminujących lub bezprawnych; g) obchodzenia systemu płatności Serwisu w celu uniknięcia należnej prowizji, jeżeli takie działanie narusza zasady korzystania z platformy; h) manipulowania opiniami i ocenami; i) zakładania kont w celu omijania blokad.
Administrator może podejmować działania w celu przeciwdziałania nadużyciom.
W przypadku stwierdzenia naruszenia Regulaminu Administrator może: a) wezwać Użytkownika do usunięcia naruszenia; b) ograniczyć widoczność oferty; c) usunąć ofertę; d) czasowo ograniczyć funkcjonalność Konta; e) zawiesić Konto; f) rozwiązać umowę o świadczenie usług drogą elektroniczną.
Działania Administratora powinny być proporcjonalne do charakteru naruszenia i zgodne z obowiązującymi przepisami, w tym przepisami rozporządzenia DSA.
Użytkownik ma prawo otrzymać uzasadnienie decyzji dotyczącej ograniczenia lub zawieszenia jego Konta w przypadkach przewidzianych przepisami prawa.

§ 12. Zgłaszanie nielegalnych treści i ofert
Każdy Użytkownik może zgłosić ofertę, która jego zdaniem narusza prawo lub Regulamin.
Zgłoszenia można przesyłać na adres: [adres e-mail do zgłoszeń].
Zgłoszenie powinno zawierać: a) uzasadnienie zgłoszenia; b) wskazanie oferty lub treści; c) dane kontaktowe zgłaszającego, jeżeli są wymagane; d) informacje umożliwiające weryfikację naruszenia.
Administrator analizuje zgłoszenia i podejmuje odpowiednie działania zgodnie z przepisami rozporządzenia o usługach cyfrowych (DSA).
Administrator może usunąć lub ograniczyć dostęp do treści nielegalnych.
Administrator nie ma obowiązku ogólnego monitorowania wszystkich treści zamieszczanych przez Użytkowników, jednak reaguje na wiarygodne zgłoszenia i informacje o naruszeniach zgodnie z obowiązującymi przepisami.

§ 13. Opinie i oceny Użytkowników
Serwis może umożliwiać wystawianie ocen i opinii dotyczących transakcji.
Opinie powinny być zgodne z rzeczywistym przebiegiem transakcji.
Zabronione jest publikowanie opinii fałszywych, obraźliwych, reklamowych lub naruszających prawa innych osób.
Administrator może usuwać opinie naruszające Regulamin lub obowiązujące przepisy prawa.
Jeżeli Serwis udostępnia opinie konsumenckie, informuje o tym, czy i w jaki sposób weryfikuje, że pochodzą one od osób, które kupiły lub używały danego produktu.
Administrator nie gwarantuje, że każda opinia będzie odzwierciedlała obiektywną ocenę produktu.

§ 14. Obowiązki podatkowe i raportowanie
Każdy Sprzedający odpowiada za prawidłowe rozliczenie podatków i innych należności publicznoprawnych związanych ze swoją działalnością.
Sprzedający prowadzący działalność gospodarczą zobowiązany jest do wystawiania dokumentów sprzedaży zgodnie z obowiązującymi przepisami.
Sprzedający prywatny odpowiada za ustalenie i rozliczenie ewentualnych obowiązków podatkowych związanych ze sprzedażą.
Administrator może być zobowiązany do gromadzenia, weryfikowania i przekazywania organom podatkowym informacji o Sprzedających oraz ich transakcjach, zgodnie z przepisami DAC7 i polskimi przepisami podatkowymi.
Użytkownik zobowiązany jest przekazać Administratorowi dane wymagane przez obowiązujące przepisy.
Odmowa przekazania wymaganych danych może skutkować ograniczeniem lub zawieszeniem możliwości sprzedaży, jeżeli jest to wymagane prawem.

§ 15. Ochrona danych osobowych
Administratorem danych osobowych Użytkowników jest podmiot prowadzący Czytella.pl.
Dane osobowe przetwarzane są zgodnie z RODO oraz obowiązującymi przepisami o ochronie danych osobowych.
Dane mogą być przetwarzane w celu: a) założenia i obsługi Konta; b) realizacji transakcji; c) obsługi płatności i dostaw; d) rozpatrywania reklamacji; e) zapewnienia bezpieczeństwa Serwisu; f) realizacji obowiązków prawnych; g) dochodzenia lub obrony roszczeń.
Dane mogą być przekazywane podmiotom obsługującym Serwis, w szczególności Stripe, InPost, dostawcom usług hostingowych i informatycznych oraz podmiotom uprawnionym na podstawie prawa.
Użytkownikowi przysługują prawa określone w RODO, w tym prawo dostępu do danych, ich sprostowania, usunięcia, ograniczenia przetwarzania i wniesienia skargi do Prezesa Urzędu Ochrony Danych Osobowych.
Szczegółowe zasady przetwarzania danych określa Polityka Prywatności dostępna w Serwisie.

§ 16. Usługi świadczone drogą elektroniczną
Administrator świadczy na rzecz Użytkowników usługi drogą elektroniczną, w szczególności: a) prowadzenie Konta; b) umożliwienie publikowania ofert; c) umożliwienie przeglądania ofert; d) udostępnienie systemu zakupowego; e) udostępnienie komunikacji między Użytkownikami; f) obsługę funkcjonalności płatniczych i dostawczych.
Usługi świadczone są za pośrednictwem sieci Internet.
Użytkownik zobowiązany jest posiadać urządzenie i oprogramowanie umożliwiające korzystanie z Serwisu.
Administrator dokłada starań, aby Serwis działał prawidłowo i nieprzerwanie, jednak nie gwarantuje nieprzerwanej dostępności wszystkich funkcjonalności.
Administrator może przeprowadzać prace techniczne i konserwacyjne.
Administrator nie odpowiada za przerwy w działaniu Serwisu wynikające z przyczyn od niego niezależnych, z zastrzeżeniem bezwzględnie obowiązujących przepisów prawa.

§ 17. Rozwiązanie umowy i usunięcie Konta
Użytkownik może w każdym czasie zrezygnować z korzystania z Serwisu i złożyć wniosek o usunięcie Konta.
Usunięcie Konta nie zwalnia Użytkownika z obowiązków wynikających z wcześniej zawartych transakcji.
Administrator może rozwiązać umowę o świadczenie usług drogą elektroniczną w przypadkach przewidzianych Regulaminem lub przepisami prawa.
W przypadku istotnego naruszenia Regulaminu Administrator może zawiesić Konto lub zakończyć świadczenie usług.
W miarę możliwości Użytkownik zostanie poinformowany o przyczynie ograniczenia lub rozwiązania umowy.
Dane, które Administrator jest zobowiązany przechowywać na podstawie przepisów prawa, mogą być przechowywane również po usunięciu Konta.

§ 18. Zmiany Regulaminu
Administrator zastrzega sobie prawo do zmiany Regulaminu z ważnych przyczyn, w szczególności: a) zmiany przepisów prawa; b) zmiany funkcjonalności Serwisu; c) zmiany sposobu obsługi płatności; d) zmiany zasad dostaw; e) zmiany wysokości prowizji; f) konieczności poprawienia bezpieczeństwa Serwisu.
Użytkownicy zostaną poinformowani o zmianach z odpowiednim wyprzedzeniem, za pośrednictwem Serwisu lub wiadomości e-mail.
Zmiany nie naruszają praw nabytych Użytkowników ani warunków transakcji zawartych przed wejściem zmian w życie.
Użytkownik, który nie akceptuje zmian, może zrezygnować z korzystania z Serwisu na zasadach określonych w Regulaminie.

§ 19. Postępowanie reklamacyjne dotyczące usług Czytella.pl
Użytkownik ma prawo złożyć reklamację dotyczącą funkcjonowania Serwisu, Konta lub usług świadczonych przez Administratora.
Reklamacje należy przesyłać na adres: [adres e-mail reklamacyjny].
Reklamacja powinna zawierać dane umożliwiające identyfikację Użytkownika, opis problemu oraz oczekiwany sposób rozwiązania.
Administrator rozpatruje reklamacje w terminie 14 dni od ich otrzymania, o ile obowiązujące przepisy nie przewidują innego terminu.
Odpowiedź na reklamację zostanie przesłana na adres e-mail Użytkownika.
Postanowienia tego paragrafu dotyczą usług świadczonych przez Administratora i nie zastępują reklamacji produktu składanej do Sprzedającego.

§ 20. Prawo właściwe i rozstrzyganie sporów
Do Regulaminu oraz usług świadczonych przez Administratora stosuje się prawo polskie.
W przypadku sporów pomiędzy Użytkownikami dotyczących sprzedaży strony powinny w pierwszej kolejności dążyć do polubownego rozwiązania sprawy.
Administrator może udostępnić narzędzia ułatwiające komunikację i rozwiązanie sporu.
Postanowienia Regulaminu nie ograniczają praw konsumentów wynikających z bezwzględnie obowiązujących przepisów prawa.
Konsument ma możliwość skorzystania z pozasądowych sposobów rozpatrywania sporów konsumenckich, w tym z pomocy właściwych instytucji i podmiotów uprawnionych.
Spory z udziałem konsumentów rozpatrywane są przez właściwe sądy zgodnie z obowiązującymi przepisami.

§ 21. Postanowienia końcowe
Regulamin jest udostępniony nieodpłatnie w Serwisie w sposób umożliwiający jego pozyskanie, odtwarzanie i utrwalanie.
W sprawach nieuregulowanych Regulaminem zastosowanie mają przepisy prawa polskiego i prawa Unii Europejskiej.
Jeżeli którekolwiek postanowienie Regulaminu okaże się nieważne lub bezskuteczne, nie wpływa to na ważność pozostałych postanowień.
Regulamin wchodzi w życie z dniem 3.12.2026.
Aktualna wersja Regulaminu jest dostępna na stronie Czytella.pl.

Koniec Regulaminu Czytella.pl
''';

const String _privacyPolicyText = '''
POLITYKA PRYWATNOŚCI SERWISU CZYTELLA.PL

§ 1. Administrator danych osobowych
Administratorem danych osobowych Użytkowników serwisu internetowego Czytella.pl jest Czytella.pl (Jednoosobowa działalność gospodarcza), NIP: 89031012873, e-mail: konrad.grabarek@yahoo.com, tel.: +48 888 992 534.

§ 2. Zakres i cele przetwarzania danych
Dane osobowe przetwarzane są zgodnie z Rozporządzeniem Parlamentu Europejskiego i Rady (UE) 2016/679 (RODO) w celu:
a) założenia, utrzymania i obsługi Konta Użytkownika (art. 6 ust. 1 lit. b RODO);
b) realizacji transakcji sprzedaży i wymiany książek pomiędzy Użytkownikami (art. 6 ust. 1 lit. b RODO);
c) obsługi płatności elektronicznych oraz rozliczeń za pośrednictwem Stripe (art. 6 ust. 1 lit. b i c RODO);
d) organizacji i monitorowania dostaw realizowanych przez InPost (art. 6 ust. 1 lit. b RODO);
e) rozpatrywania reklamacji, zgłoszeń oraz dochodzenia lub obrony przed roszczeniami (art. 6 ust. 1 lit. f RODO);
f) zapewnienia bezpieczeństwa Serwisu oraz przeciwdziałania nadużyciom (art. 6 ust. 1 lit. f RODO);
g) wypełnienia obowiązków prawnych i podatkowych ciążących na Administratorze, w tym wynikających z dyrektywy DAC7 (art. 6 ust. 1 lit. c RODO).

§ 3. Odbiorcy danych
Dane osobowe mogą być przekazywane wyłącznie w zakresie niezbędnym do realizacji usług podmiotom współpracującym z Administratorem, w szczególności:
- operatorowi płatności Stripe (w tym Stripe Connect),
- operatorowi logistycznemu InPost,
- dostawcom usług hostingowych, chmurowych i infrastruktury IT,
- organom publicznym uprawnionym na podstawie obowiązujących przepisów prawa.

§ 4. Okres przechowywania danych
Dane osobowe przechowywane są przez okres korzystania z Konta w Serwisie, a po jego usunięciu – przez okres wymagany przepisami prawa (w szczególności przepisami podatkowymi i rachunkowymi) lub do momentu przedawnienia ewentualnych roszczeń.

§ 5. Prawa Użytkownika
Każdemu Użytkownikowi przysługuje prawo do:
- dostępu do swoich danych osobowych oraz uzyskania ich kopii,
- sprostowania (poprawiania) nieprawidłowych lub niekompletnych danych,
- usunięcia danych („prawo do bycia zapomnianym”),
- ograniczenia przetwarzania danych,
- przenoszenia danych,
- wniesienia sprzeciwu wobec przetwarzania danych na podstawie prawnie uzasadnionego interesu Administratora,
- wniesienia skargi do Prezesa Urzędu Ochrony Danych Osobowych (PUODO).

§ 6. Kontakt w sprawie danych osobowych
Wszelkie wnioski i pytania dotyczące przetwarzania danych osobowych można kierować na adres e-mail: konrad.grabarek@yahoo.com.
''';

const String _cookiesText = '''
POLITYKA COOKIES SERWISU CZYTELLA.PL

§ 1. Czym są pliki cookies?
Pliki cookies (tzw. „ciasteczka”) to niewielkie pliki tekstowe zapisywane w pamięci przeglądarki lub urządzenia Użytkownika podczas korzystania z Serwisu Czytella.pl. Serwis może wykorzystywać także zbliżone technologie pamięci lokalnej przeglądarki (np. localStorage) w celu zapewnienia prawidłowego działania aplikacji.

§ 2. Rodzaje wykorzystywanych plików cookies
1. Niezbędne (techniczne) – konieczne do prawidłowego funkcjonowania Serwisu, w tym utrzymania sesji logowania, obsługi koszyka, formularzy oraz zapewnienia bezpieczeństwa. Są zawsze aktywne.
2. Funkcjonalne – umożliwiające zapamiętanie preferencji Użytkownika (np. wybranego motywu jasnego/ciemnego czy ustawień wyszukiwania).
3. Analityczne (Google Tag Manager / Google Analytics 4) – wykorzystywane wyłącznie za wyraźną zgodą Użytkownika w celu tworzenia zanonimizowanych statystyk odwiedzin i ulepszania działania Serwisu (dostawca: Google Ireland Limited). Zgodę można w każdej chwili zmienić lub wycofać.
4. Zewnętrznych dostawców – w trakcie korzystania z płatności Stripe lub mapy punktów odbioru InPost (Geowidget), zewnętrzni operatorzy mogą stosować własne pliki cookies niezbędne do realizacji płatności lub wyboru paczkomatu zgodnie z ich politykami prywatności.

§ 3. Zarządzanie plikami cookies
Użytkownik może w każdej chwili zmienić ustawienia zgody na analityczne pliki cookies za pomocą przycisku „Ustawienia cookies” w Serwisie, a także zmienić ustawienia dotyczące plików cookies w swojej przeglądarce internetowej, w tym zablokować ich zapisywanie lub usunąć już zapisane pliki. Ograniczenie stosowania niezbędnych plików cookies może jednak wpłynąć na niektóre funkcjonalności Serwisu (np. logowanie lub finalizację płatności).
''';
