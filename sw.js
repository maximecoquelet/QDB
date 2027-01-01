/* =====================================================================
   SERRE — service d'application installable
   ---------------------------------------------------------------------
   v58.36 — « version en cache d'abord » (auparavant « réseau d'abord »).

   Sur téléphone, chaque ouverture redemandait au serveur la trentaine de
   fichiers de l'application (2 Mo) avant d'afficher quoi que ce soit ;
   par réseau faible, l'application semblait bloquée.

   Désormais :
   - à l'installation d'une version, ses fichiers sont téléchargés une
     fois et rangés dans le cache nommé d'après la version (CACHE) ;
   - les ouvertures suivantes sont servies depuis ce cache, sans attendre
     le réseau ;
   - le navigateur relit sw.js (jamais mis en cache, cf. netlify.toml) à
     chaque ouverture : si CACHE a changé, la nouvelle version s'installe
     en arrière-plan, l'ancien cache est supprimé et la page se recharge
     si l'on vient d'ouvrir l'application (voir 90-init.js).

   RÈGLE DE PUBLICATION : changer CACHE à CHAQUE mise en ligne (numéro de
   version). Sinon, les appareils garderaient les anciens fichiers.

   Les données (Supabase) et le service Render ne passent JAMAIS par ce
   cache : aucune donnée de dossier n'est stockée sur l'appareil.
   ===================================================================== */
const CACHE = "serre-app-v58.36";

/* Fichiers chargés à chaque ouverture. Les bibliothèques lourdes utilisées
   à la demande (Excel, PDF) sont mises en cache à leur premier usage. */
const FICHIERS = [
  "./",
  "index.html",
  "manifest.webmanifest",
  "assets/css/app.css",
  "assets/fonts/polices.css",
  "assets/fonts/inter-latin.woff2",
  "assets/fonts/source-serif-4-latin.woff2",
  "assets/vendor/supabase-js-2.118.0.min.js",
  "assets/icons/icone-192.png",
  "assets/icons/icone-512.png",
  "assets/icons/apple-touch-icon.png",
  "assets/js/00-core.js",
  "assets/js/10-models-core.js",
  "assets/js/11-models-bnc-lmnp.js",
  "assets/js/12-models-exceptionnels-sci.js",
  "assets/js/20-pricing.js",
  "assets/js/30-letter-content.js",
  "assets/js/31-letter-content-missions.js",
  "assets/js/40-state-data.js",
  "assets/js/41-questionnaires.js",
  "assets/js/50-ui-shell.js",
  "assets/js/51-ui-portfolio.js",
  "assets/js/52-ui-dossier.js",
  "assets/js/53-ui-questionnaire.js",
  "assets/js/54-ui-documents.js",
  "assets/js/55-ui-models.js",
  "assets/js/56-ui-letters.js",
  "assets/js/57-ui-admin.js",
  "assets/js/58-questionnaires-ui.js",
  "assets/js/59-facturation-juridique.js",
  "assets/js/59b-enregistrements.js",
  "assets/js/59c-pieces-debours.js",
  "assets/js/60-actions.js",
  "assets/js/62-teams.js",
  "assets/js/70-document-engine.js",
  "assets/js/90-init.js"
];

self.addEventListener("install", e => {
  e.waitUntil((async () => {
    const c = await caches.open(CACHE);
    /* cache:"reload" : contourne le cache HTTP du navigateur, pour ranger
       les fichiers de CETTE version et non une copie plus ancienne. Un
       fichier en échec n'empêche pas l'installation : il sera demandé au
       réseau à son premier usage. */
    await Promise.all(FICHIERS.map(async f => {
      try {
        const rep = await fetch(new Request(f, { cache: "reload" }));
        if (rep.ok) await c.put(f, rep);
      } catch (_) {}
    }));
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", e => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", e => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;          /* Supabase, Render… : non intercepté */
  if (url.pathname.startsWith("/supabase/") || url.pathname.startsWith("/serveur-render/") || url.pathname.startsWith("/docs/")) return;
  e.respondWith((async () => {
    const c = await caches.open(CACHE);
    const nav = req.mode === "navigate";
    const enCache = nav
      ? (await c.match("./")) || (await c.match("index.html"))
      : await c.match(req);
    if (enCache) return enCache;
    try {
      const rep = await fetch(req);
      if (rep.ok && rep.type === "basic" && !nav) c.put(req, rep.clone()).catch(() => {});
      return rep;
    } catch (err) {
      const secours = await caches.match(req, { ignoreSearch: true });
      if (secours) return secours;
      throw err;
    }
  })());
});
