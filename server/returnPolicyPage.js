/**
 * Renders a standalone, crawlable HTML page with Czytella's 14-day return
 * and complaint policy for Google Merchant Center verification and customers.
 *
 * @param {{ baseUrl?: string, contactEmail?: string }} [options]
 * @returns {string}
 */
function buildReturnPolicyHtml(options = {}) {
  const baseUrl = String(options.baseUrl || 'https://czytella.pl').replace(/\/$/, '');
  const contactEmail = String(options.contactEmail || 'konrad.grabarek@yahoo.com').trim();

  return `<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Zasady zwrotów i reklamacji (14 dni) | Czytella</title>
  <meta name="description" content="Zasady zwrotów i reklamacji w serwisie Czytella. Masz 14 dni na zwrot zakupionej książki od momentu otrzymania przesyłki.">
  <meta name="robots" content="index, follow">
  <link rel="canonical" href="${baseUrl}/zasady-zwrotow">
  <style>
    :root {
      --bg: #f6f7f4;
      --card: #ffffff;
      --text: #1b241d;
      --muted: #526056;
      --accent: #2e6f40;
      --border: #dfe5df;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Inter, Arial, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.65;
    }
    .container {
      max-width: 820px;
      margin: 0 auto;
      padding: 32px 20px 56px;
    }
    .topbar {
      display: flex;
      justify-content: space-between;
      align-items: center;
      margin-bottom: 24px;
    }
    .brand {
      font-size: 1.25rem;
      font-weight: 700;
      color: var(--accent);
      text-decoration: none;
    }
    .back-link {
      font-size: 0.95rem;
      color: var(--accent);
      text-decoration: none;
      font-weight: 500;
    }
    .back-link:hover { text-decoration: underline; }
    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 32px;
      box-shadow: 0 2px 12px rgba(0, 0, 0, 0.04);
    }
    h1 {
      margin-top: 0;
      font-size: 1.8rem;
      line-height: 1.25;
      color: var(--text);
    }
    .lead {
      font-size: 1.05rem;
      color: var(--muted);
      margin-bottom: 24px;
    }
    .highlight {
      background: #eef6f0;
      border-left: 4px solid var(--accent);
      padding: 14px 18px;
      border-radius: 6px;
      margin-bottom: 28px;
      font-weight: 500;
    }
    h2 {
      font-size: 1.2rem;
      margin-top: 28px;
      margin-bottom: 10px;
      color: var(--text);
    }
    ul, ol {
      padding-left: 20px;
      margin: 8px 0 16px;
    }
    li { margin-bottom: 6px; }
    .contact-box {
      margin-top: 28px;
      padding-top: 20px;
      border-top: 1px solid var(--border);
      font-size: 0.95rem;
      color: var(--muted);
    }
    a { color: var(--accent); }
    @media (max-width: 600px) {
      .card { padding: 22px 18px; }
      h1 { font-size: 1.45rem; }
    }
  </style>
</head>
<body>
  <div class="container">
    <div class="topbar">
      <a class="brand" href="${baseUrl}">Czytella</a>
      <a class="back-link" href="${baseUrl}">← Wróć do sklepu</a>
    </div>

    <main class="card">
      <h1>Zasady zwrotów i reklamacji</h1>
      <p class="lead">Przejrzyste zasady zwrotów książek zakupionych za pośrednictwem platformy Czytella.</p>

      <div class="highlight">
        Masz <strong>14 dni kalendarzowych</strong> od dnia otrzymania przesyłki na zgłoszenie zwrotu zakupionej książki.
      </div>

      <h2>1. Termin na zwrot (14 dni)</h2>
      <p>
        Kupujący ma prawo zwrócić zakupioną książkę w terminie <strong>14 dni kalendarzowych</strong> od daty doręczenia przesyłki
        (odbioru z paczkomatu lub od kuriera), bez konieczności podawania przyczyny w przypadku zakupu od przedsiębiorcy,
        oraz w ramach ochrony kupujących w serwisie Czytella.
      </p>

      <h2>2. Warunki przyjęcia zwrotu</h2>
      <ul>
        <li>Zwracana książka musi być w takim samym stanie, w jakim została dostarczona (bez nowych uszkodzeń, zagięć, notatek czy śladów zalania).</li>
        <li>Przesyłkę zwrotną należy starannie zabezpieczyć na czas transportu (np. w kartonie lub kopercie bąbelkowej), aby nie uległa uszkodzeniu.</li>
        <li>Po zaakceptowaniu zgłoszenia zwrotu kupujący ma 14 dni na odesłanie paczki.</li>
      </ul>

      <h2>3. Jak zgłosić zwrot lub reklamację?</h2>
      <ol>
        <li>Zaloguj się na swoje konto w serwisie <a href="${baseUrl}">Czytella</a>.</li>
        <li>Przejdź do panelu zamówień, otwórz zakładkę <strong>Zwroty i problemy</strong> i wybierz <strong>Zwrot / Reklamacja</strong> przy odpowiednim zamówieniu.</li>
        <li>Wybierz typ zgłoszenia (<em>Zwrot</em> lub <em>Reklamacja</em>), opisz powód i wyślij wniosek.</li>
        <li>W razie pytań lub problemów technicznych napisz do nas na adres: <a href="mailto:${contactEmail}">${contactEmail}</a>.</li>
      </ol>

      <h2>4. Koszty przesyłki zwrotnej</h2>
      <ul>
        <li><strong>Zwykły zwrot (odstąpienie od zakupu):</strong> bezpośredni koszt odesłania książki pokrywa kupujący.</li>
        <li><strong>Reklamacja (książka niezgodna z opisem lub uszkodzona w transporcie):</strong> koszt przesyłki zwrotnej pokrywa sprzedający po pozytywnym rozpatrzeniu zgłoszenia.</li>
      </ul>

      <h2>5. Termin i sposób zwrotu środków</h2>
      <p>
        Zwrot pieniędzy realizowany jest niezwłocznie, nie później niż w ciągu <strong>14 dni kalendarzowych</strong> od momentu otrzymania zwróconej książki przez sprzedającego
        (lub potwierdzenia jej nadania). Środki są zwracane automatycznie na tę samą metodę płatności (za pośrednictwem operatora Stripe), która została użyta podczas zakupu.
      </p>

      <h2>6. Wyłączenia</h2>
      <p>
        Zasady zwrotu pieniędzy dotyczą transakcji zakupu („Kup teraz”). W przypadku bezpłatnej wymiany książek między użytkownikami ewentualne spory rozstrzygane są poprzez panel zgłoszeń i moderację Czytella.
      </p>

      <div class="contact-box">
        <strong>Kontakt i obsługa zwrotów:</strong><br>
        Serwis Czytella — <a href="${baseUrl}">${baseUrl}</a><br>
        E-mail: <a href="mailto:${contactEmail}">${contactEmail}</a>
      </div>
    </main>
  </div>
</body>
</html>
`;
}

module.exports = {
  buildReturnPolicyHtml,
};
