# Project memory

## Product intent & audience

- Tweedehands voetbalshirts-marktplaats (webapp): gebruikers verkopen shirts via advertenties, kunnen bieden, favorieten, berichten, meldingen, reviews en bestellingen plaatsen.
- Nederlandstalig publiek; UI en communicatie in het Nederlands.

## Brand personality & voice

- Behulpzaam, helder, vlot Nederlands; uitleg aan de gebruiker in gewone taal zonder jargon.

## Visual design & UX direction

- Klassieke hosting vervangen door server-levering: `index.html` wordt direct door de backend-server geserveerd (nodig voor serverroutes en AI-zoekfuncties).
- Fronten gebruiken advertentie-id's met voorvoegsel (`p<uuid>` / `u<uuid>`); backend moet die correct parseren.

## Decisions, constraints & rationale

- Volledige database (Supabase-stijl) opgebouwd: accounts/profielen, advertenties, favorieten, biedingen, berichten, meldingen, reviews, bestellingen — met RLS: enkel eigen gegevens, advertenties/profielen publiek leesbaar.
- Foto-opslag bucket: uploaden alleen voor ingelogde gebruikers, lezen publiek.
- Profiel wordt automatisch aangemaakt bij registratie met gekozen naam en locatie.
- Server leest `.env`/instellingen automatisch (standaardoplossing toegevoegd; lees eerder niet automatisch).
- AI-fotoanalyse schrijft naar tabel `listing_image_analysis`: server-side only, geen publieke rechten — bewust volledig afgesloten, waarschuwing bij security scan hierover is verwacht.
- Advertentie-id's met voorvoegsel worden nu ook backend-correct begrepen.
- Externe sleutels (Stripe-betalingen, AI-zoekfuncties) moeten bij self-hosting handmatig op de server gezet worden; staan gemarkeerd in de installatiehandleiding.
- Getest: registratie → auto-profiel → shirt adverteren → publiek zichtbaar → favorieten → bestellingen. Database security scan schoon.

## Open questions & assumptions

- Productiehosting met server en externe API-sleutels (Stripe, AI) is nog niet bevestigd.
- Eerdere database is vervangen; aanname dat oude data niet hersteld hoeft te worden.