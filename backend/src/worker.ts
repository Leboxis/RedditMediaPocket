/// <reference types="@cloudflare/workers-types" />

// Tout le code et les commentaires sont en français.
// Backend de RedditMediaPocket : Worker Cloudflare + base D1 (SQLite dans le cloud).
// Deux usages : synchroniser l'écran Suivis et restaurer les sessions WebKit
// (cookies des sites) après une réinstallation de l'application.

export interface Env {
  DB: D1Database;
  API_KEY: string;
  /**
   * Origine autorisée pour un éventuel client web. Vide par défaut : l'app iOS
   * est un client natif et n'a besoin d'aucun en-tête CORS.
   */
  ALLOWED_ORIGIN?: string;
}

/** Sites dont les cookies de session peuvent être synchronisés. */
const SITES_SESSION = new Set(["reddit", "x", "tiktok", "instagram"]);
const MAX_COOKIES_PAR_SITE = 400;
const MAX_LONGUEUR_CORPS = 1_000_000;
const MAX_LONGUEUR_CHAMP = 8_192;

/** Tentatives d'authentification ratées tolérées par minute et par adresse. */
const TENTATIVES_MAX = 10;
const TENTATIVES_FENETRE_MS = 60_000;

/**
 * En-têtes CORS : aucune origine n'est autorisée par défaut.
 *
 * L'app iOS est un client natif, qui n'envoie ni `Origin` ni prévol. Le `*`
 * précédent ouvrait l'API à n'importe quelle page web ouverte dans le
 * navigateur du téléphone, avec la clé de l'utilisateur. `ALLOWED_ORIGIN`
 * rétablit une origine précise si un client web est ajouté un jour.
 */
function entetesCors(requete: Request, env: Env): Record<string, string> {
  const autorisee = env.ALLOWED_ORIGIN?.trim();
  const origine = requete.headers.get("Origin");
  if (!autorisee || !origine || origine !== autorisee) return {};
  return {
    "Access-Control-Allow-Origin": autorisee,
    "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, X-API-Key",
    "Access-Control-Max-Age": "600",
    "Vary": "Origin",
  };
}

/** Ligne brute telle que renvoyée par D1. */
interface LigneItem {
  id: number;
  type: string | null;
  name: string;
  description: string | null;
  data: string | null;
  created_at: string;
  updated_at: string | null;
}

/** Ligne de la table `cookies`, une par site. */
interface LigneCookie {
  site: string;
  data: string;
  created_at: string;
  updated_at: string | null;
}

/** Réponse JSON. Les en-têtes CORS sont ajoutés par les routes qui en ont besoin. */
function json(corps: unknown, statut = 200, entetes: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(corps), {
    status: statut,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      ...entetes,
    },
  });
}

/** Erreur normalisée : {"erreur": "..."}. */
function erreur(statut: number, message: string): Response {
  return json({ erreur: message }, statut);
}

/** Méthode non autorisée sur une route connue. */
function nonAutorise(): Response {
  return erreur(405, "Méthode non autorisée");
}

/**
 * Comparaison à temps constant : une comparaison `!==` sort au premier octet
 * différent et laisse mesurer la clé octet par octet.
 */
export function egalConstant(gauche: string, droite: string): boolean {
  const a = new TextEncoder().encode(gauche);
  const b = new TextEncoder().encode(droite);
  let difference = a.length ^ b.length;
  const longueur = Math.max(a.length, b.length);
  for (let i = 0; i < longueur; i += 1) {
    difference |= (a[i] ?? 0) ^ (b[i] ?? 0);
  }
  return difference === 0;
}

/** Fenêtre glissante des échecs d'authentification, par adresse cliente. */
const tentatives = new Map<string, number[]>();

function adresseCliente(requete: Request): string {
  return requete.headers.get("CF-Connecting-IP")?.trim() || "inconnue";
}

function historiqueRecent(cle: string, maintenant: number): number[] {
  const historique = (tentatives.get(cle) ?? []).filter(
    (instant) => maintenant - instant < TENTATIVES_FENETRE_MS
  );
  if (historique.length === 0) tentatives.delete(cle);
  else tentatives.set(cle, historique);
  return historique;
}

function tropDeTentatives(requete: Request, maintenant = Date.now()): boolean {
  return historiqueRecent(adresseCliente(requete), maintenant).length >= TENTATIVES_MAX;
}

/** Nombre maximal d'adresses suivies simultanément en mémoire. */
const TENTATIVES_MAX_ADRESSES = 1_000;

function noterEchec(requete: Request, maintenant = Date.now()): void {
  const cle = adresseCliente(requete);
  if (tentatives.size >= TENTATIVES_MAX_ADRESSES && !tentatives.has(cle)) {
    for (const [adresse, instants] of tentatives) {
      if (instants.every((instant) => maintenant - instant >= TENTATIVES_FENETRE_MS)) {
        tentatives.delete(adresse);
      }
    }
    while (tentatives.size >= TENTATIVES_MAX_ADRESSES) {
      const plusAncienne = tentatives.keys().next().value;
      if (plusAncienne === undefined) break;
      tentatives.delete(plusAncienne);
    }
  }
  const historique = historiqueRecent(cle, maintenant);
  historique.push(maintenant);
  tentatives.set(cle, historique);
}

/** Remise à zéro du compteur d'échecs : réservée aux tests. */
export function reinitialiserTentatives(): void {
  tentatives.clear();
}

/**
 * Vérifie la clé API sur toutes les routes protégées.
 * La clé n'est jamais journalisée, même en cas d'échec, et les échecs répétés
 * d'une même adresse sont refusés au bout de dix essais par minute.
 */
export function verifierCle(requete: Request, env: Env): Response | null {
  if (!env.API_KEY) {
    return erreur(
      500,
      "Clé API serveur absente : exécutez « npx wrangler secret put API_KEY » puis redéployez."
    );
  }
  if (tropDeTentatives(requete)) {
    return erreur(429, "Trop de tentatives d'authentification : réessaie dans une minute");
  }
  const fournie = requete.headers.get("X-API-Key") ?? "";
  if (!egalConstant(fournie, env.API_KEY)) {
    noterEchec(requete);
    return erreur(401, "Non autorisé");
  }
  tentatives.delete(adresseCliente(requete));
  return null;
}

/** Lit un corps JSON d'objet. Un corps vide est accepté comme un objet vide. */
async function lireCorps(
  requete: Request,
  limiteOctets = MAX_LONGUEUR_CORPS
): Promise<Record<string, unknown> | Response> {
  try {
    const enteteLongueur = requete.headers.get("Content-Length");
    if (enteteLongueur !== null) {
      const declaree = Number(enteteLongueur);
      if (Number.isFinite(declaree) && declaree > limiteOctets) {
        return erreur(413, "Corps trop volumineux");
      }
    }
    let texte: string;
    if (requete.body) {
      const lecteur = requete.body.getReader();
      const morceaux: Uint8Array[] = [];
      let total = 0;
      while (true) {
        const { done, value } = await lecteur.read();
        if (done) break;
        if (value) {
          total += value.byteLength;
          if (total > limiteOctets) {
            await lecteur.cancel();
            return erreur(413, "Corps trop volumineux");
          }
          morceaux.push(value);
        }
      }
      const assemble = new Uint8Array(total);
      let decalage = 0;
      for (const morceau of morceaux) {
        assemble.set(morceau, decalage);
        decalage += morceau.byteLength;
      }
      texte = new TextDecoder().decode(assemble);
    } else {
      texte = await requete.text();
      if (new TextEncoder().encode(texte).byteLength > limiteOctets) {
        return erreur(413, "Corps trop volumineux");
      }
    }
    if (!texte.trim()) return {};
    const valeur: unknown = JSON.parse(texte);
    if (typeof valeur !== "object" || valeur === null || Array.isArray(valeur)) {
      return erreur(400, "Corps JSON invalide : un objet est attendu");
    }
    return valeur as Record<string, unknown>;
  } catch {
    return erreur(400, "Corps JSON invalide");
  }
}

/** `data` est stocké en TEXT : on le redésérialise en objet JSON pour le client. */
function donneesObjet(brut: string | null): unknown {
  if (!brut) return null;
  try {
    return JSON.parse(brut) as unknown;
  } catch {
    return null;
  }
}

/** Convertit une ligne D1 en élément renvoyé au client (clés en snake_case). */
function versItem(ligne: LigneItem) {
  return {
    id: ligne.id,
    name: ligne.name,
    description: ligne.description,
    type: ligne.type,
    data: donneesObjet(ligne.data),
    created_at: ligne.created_at,
    updated_at: ligne.updated_at,
  };
}

/** Valide un identifiant numérique positif. */
function identifiant(brut: string): number | null {
  if (!/^\d+$/.test(brut)) return null;
  const valeur = Number.parseInt(brut, 10);
  return Number.isSafeInteger(valeur) && valeur > 0 ? valeur : null;
}

/** Liste paginée, avec filtres optionnels « search » et « type ». */
async function lister(requete: Request, env: Env): Promise<Response> {
  const url = new URL(requete.url);
  const limiteBrute = Number.parseInt(url.searchParams.get("limit") ?? "20", 10);
  const limit = Number.isFinite(limiteBrute)
    ? Math.min(100, Math.max(1, limiteBrute))
    : 20;
  const pageBrute = Number.parseInt(url.searchParams.get("page") ?? "1", 10);
  const page =
    Number.isSafeInteger(pageBrute) &&
    pageBrute >= 1 &&
    Number.isSafeInteger((pageBrute - 1) * limit)
      ? pageBrute
      : 1;
  const recherche = (url.searchParams.get("search") ?? "").trim();
  const type = (url.searchParams.get("type") ?? "").trim();

  const conditions: string[] = [];
  const valeurs: (string | number)[] = [];
  if (type) {
    conditions.push("type = ?");
    valeurs.push(type);
  }
  if (recherche) {
    conditions.push("(name LIKE ? ESCAPE '\\' OR description LIKE ? ESCAPE '\\')");
    const echappee = recherche.replace(/[\\%_]/g, "\\$&");
    const motif = `%${echappee}%`;
    valeurs.push(motif, motif);
  }
  const ou = conditions.length ? ` WHERE ${conditions.join(" AND ")}` : "";

  // Requêtes préparées uniquement : aucune donnée utilisateur n'est concaténée dans le SQL.
  const denombrement = await env.DB.prepare(
    `SELECT COUNT(*) AS total FROM items${ou}`
  )
    .bind(...valeurs)
    .first<{ total: number }>();
  const total = denombrement?.total ?? 0;
  const pages = Math.max(1, Math.ceil(total / limit));

  const resultat = await env.DB.prepare(
    `SELECT * FROM items${ou} ORDER BY id DESC LIMIT ? OFFSET ?`
  )
    .bind(...valeurs, limit, (page - 1) * limit)
    .all<LigneItem>();

  return json({
    page,
    limit,
    total,
    pages,
    items: resultat.results.map(versItem),
  });
}

/** Lecture d'un élément par identifiant. */
async function lireUn(id: number, env: Env): Promise<Response> {
  const ligne = await env.DB.prepare("SELECT * FROM items WHERE id = ?")
    .bind(id)
    .first<LigneItem>();
  if (!ligne) return erreur(404, "Élément introuvable");
  return json(versItem(ligne));
}

/** Création d'un élément. */
async function creer(requete: Request, env: Env): Promise<Response> {
  const corps = await lireCorps(requete);
  if (corps instanceof Response) return corps;

  const nom = typeof corps.name === "string" ? corps.name.trim() : "";
  if (!nom) return erreur(400, "Le champ « name » est obligatoire et non vide");

  const type = typeof corps.type === "string" && corps.type.trim()
    ? corps.type.trim()
    : null;
  const description = typeof corps.description === "string"
    ? corps.description
    : null;
  const data = corps.data === undefined || corps.data === null
    ? null
    : JSON.stringify(corps.data);

  const ligne = await env.DB.prepare(
    "INSERT INTO items (type, name, description, data) VALUES (?, ?, ?, ?) RETURNING *"
  )
    .bind(type, nom, description, data)
    .first<LigneItem>();

  return json(ligne ? versItem(ligne) : { erreur: "Insertion impossible" }, ligne ? 201 : 500);
}

/** Modification partielle : un champ absent garde sa valeur actuelle. */
async function modifier(id: number, requete: Request, env: Env): Promise<Response> {
  const actuel = await env.DB.prepare("SELECT * FROM items WHERE id = ?")
    .bind(id)
    .first<LigneItem>();
  if (!actuel) return erreur(404, "Élément introuvable");

  const corps = await lireCorps(requete);
  if (corps instanceof Response) return corps;

  if ("name" in corps) {
    const nom = typeof corps.name === "string" ? corps.name.trim() : "";
    if (!nom) return erreur(400, "Le champ « name » ne peut pas être vide");
  }

  const nom = "name" in corps && typeof corps.name === "string"
    ? corps.name.trim()
    : actuel.name;
  const type = "type" in corps
    ? (typeof corps.type === "string" && corps.type.trim() ? corps.type.trim() : null)
    : actuel.type;
  const description = "description" in corps
    ? (typeof corps.description === "string" ? corps.description : null)
    : actuel.description;
  const data = "data" in corps
    ? (corps.data === undefined || corps.data === null ? null : JSON.stringify(corps.data))
    : actuel.data;

  const ligne = await env.DB.prepare(
    "UPDATE items SET name = ?, type = ?, description = ?, data = ?, updated_at = datetime('now') WHERE id = ? RETURNING *"
  )
    .bind(nom, type, description, data, id)
    .first<LigneItem>();

  if (!ligne) return erreur(404, "Élément introuvable");
  return json(versItem(ligne));
}

/** Suppression d'un élément. */
async function supprimer(id: number, env: Env): Promise<Response> {
  const resultat = await env.DB.prepare("DELETE FROM items WHERE id = ?")
    .bind(id)
    .run();
  const nombre = (resultat.meta as { changes?: number }).changes ?? 0;
  if (nombre === 0) return erreur(404, "Élément introuvable");
  return json({ message: "Élément supprimé", id });
}

// Chiffrement au repos des sessions

/**
 * Les cookies de session valent un accès complet aux comptes Reddit, X, TikTok
 * et Instagram. Ils sont chiffrés en AES-GCM avec une clé dérivée de `API_KEY`
 * (HKDF) : une copie de la base D1 ne suffit plus à les lire, sans nouvelle
 * valeur à configurer sur le Worker.
 */
interface EnveloppeCookie {
  v: 1;
  iv: string;
  data: string;
}

async function cleDeChiffrement(env: Env): Promise<CryptoKey> {
  const encodeur = new TextEncoder();
  const base = await crypto.subtle.importKey(
    "raw",
    encodeur.encode(env.API_KEY),
    "HKDF",
    false,
    ["deriveKey"]
  );
  return crypto.subtle.deriveKey(
    {
      name: "HKDF",
      hash: "SHA-256",
      salt: encodeur.encode("reddit-media-pocket/cookies/v1"),
      info: encodeur.encode("aes-gcm-256"),
    },
    base,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"]
  );
}

function enBase64(octets: Uint8Array): string {
  let binaire = "";
  for (const octet of octets) binaire += String.fromCharCode(octet);
  return btoa(binaire);
}

function depuisBase64(texte: string): Uint8Array {
  const binaire = atob(texte);
  const octets = new Uint8Array(binaire.length);
  for (let i = 0; i < binaire.length; i += 1) octets[i] = binaire.charCodeAt(i);
  return octets;
}

function estEnveloppe(valeur: unknown): valeur is EnveloppeCookie {
  if (typeof valeur !== "object" || valeur === null || Array.isArray(valeur)) return false;
  const objet = valeur as Record<string, unknown>;
  return objet.v === 1 && typeof objet.iv === "string" && typeof objet.data === "string";
}

/** Chiffre une valeur JSON et renvoie l'enveloppe sérialisée. */
export async function chiffrer(valeur: unknown, env: Env): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const clair = new TextEncoder().encode(JSON.stringify(valeur));
  const chiffre = await crypto.subtle.encrypt(
    { name: "AES-GCM", iv },
    await cleDeChiffrement(env),
    clair
  );
  const enveloppe: EnveloppeCookie = {
    v: 1,
    iv: enBase64(iv),
    data: enBase64(new Uint8Array(chiffre)),
  };
  return JSON.stringify(enveloppe);
}

/**
 * Déchiffre une enveloppe. Une valeur héritée, écrite en clair par une version
 * précédente, est renvoyée telle quelle ; elle sera chiffrée au prochain envoi.
 * Une enveloppe illisible (clé changée) donne `null` : on préfère une absence
 * de session à une erreur bloquante.
 */
export async function dechiffrer(texte: string, env: Env): Promise<unknown | null> {
  let valeur: unknown;
  try {
    valeur = JSON.parse(texte);
  } catch {
    return null;
  }
  if (!estEnveloppe(valeur)) return valeur;
  try {
    const clair = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv: depuisBase64(valeur.iv) },
      await cleDeChiffrement(env),
      depuisBase64(valeur.data)
    );
    return JSON.parse(new TextDecoder().decode(clair));
  } catch {
    return null;
  }
}

/** Valide un cookie sérialisé, sans jamais journaliser sa valeur. */
export function cookieValide(valeur: unknown): boolean {
  if (typeof valeur !== "object" || valeur === null || Array.isArray(valeur)) return false;
  const cookie = valeur as Record<string, unknown>;
  for (const cle of ["name", "domain"] as const) {
    const champ = cookie[cle];
    if (typeof champ !== "string" || !champ.trim() || champ.length > MAX_LONGUEUR_CHAMP) return false;
  }
  const chemin = cookie.path;
  if (typeof chemin !== "string" || chemin.length > MAX_LONGUEUR_CHAMP) return false;
  const valeurCookie = cookie.value;
  if (typeof valeurCookie !== "string" || valeurCookie.length > MAX_LONGUEUR_CHAMP) return false;
  if ("expires" in cookie && cookie.expires !== null &&
      (typeof cookie.expires !== "number" || !Number.isFinite(cookie.expires))) return false;
  for (const cle of ["secure", "httpOnly"] as const) {
    if (cle in cookie && typeof cookie[cle] !== "boolean") return false;
  }
  if (
    "version" in cookie &&
    cookie.version !== null &&
    (typeof cookie.version !== "number" || !Number.isInteger(cookie.version))
  ) {
    return false;
  }
  for (const cle of ["comment", "commentURL"] as const) {
    if (cle in cookie && cookie[cle] !== null) {
      const champ = cookie[cle];
      if (typeof champ !== "string" || champ.length > MAX_LONGUEUR_CHAMP) return false;
    }
  }
  if ("portList" in cookie && cookie.portList !== null) {
    if (
      !Array.isArray(cookie.portList) ||
      cookie.portList.length > 64 ||
      !cookie.portList.every((port) => typeof port === "number" && Number.isInteger(port) && port > 0 && port <= 65535)
    ) {
      return false;
    }
  }
  return true;
}

/** Valide la carte { site: [cookies] } : seuls les quatre sites connus sont acceptés. */
export function validerSites(corps: Record<string, unknown>): Record<string, unknown[]> | Response {
  if (!("sites" in corps)) return erreur(400, "Le champ « sites » est obligatoire");
  const brut = corps.sites;
  if (typeof brut !== "object" || brut === null || Array.isArray(brut)) {
    return erreur(400, "« sites » doit être un objet");
  }
  const sortie: Record<string, unknown[]> = {};
  for (const [site, valeur] of Object.entries(brut as Record<string, unknown>)) {
    if (!SITES_SESSION.has(site)) return erreur(400, `Site inconnu : ${site}`);
    if (!Array.isArray(valeur)) return erreur(400, `Les cookies de « ${site} » doivent être une liste`);
    if (valeur.length > MAX_COOKIES_PAR_SITE) {
      return erreur(400, `Trop de cookies pour « ${site} » (max. ${MAX_COOKIES_PAR_SITE})`);
    }
    if (!valeur.every(cookieValide)) return erreur(400, `Cookie invalide pour « ${site} »`);
    sortie[site] = valeur;
  }
  return sortie;
}

/** Lit tous les cookies sauvegardés, par site, après déchiffrement. */
async function lireCookies(env: Env): Promise<Response> {
  const resultat = await env.DB.prepare("SELECT site, data, updated_at FROM cookies ORDER BY site")
    .all<LigneCookie>();
  const sites: Record<string, unknown> = {};
  let derniere: string | null = null;
  for (const ligne of resultat.results) {
    const dechiffre = await dechiffrer(ligne.data, env);
    sites[ligne.site] = Array.isArray(dechiffre) ? dechiffre : [];
    if (ligne.updated_at && (!derniere || ligne.updated_at > derniere)) derniere = ligne.updated_at;
  }
  return json({ sites, updated_at: derniere });
}

/** Remplace les cookies d'un site. Une liste vide supprime la ligne du site. */
async function ecrireCookies(requete: Request, env: Env): Promise<Response> {
  const corps = await lireCorps(requete);
  if (corps instanceof Response) return corps;
  const sites = validerSites(corps);
  if (sites instanceof Response) return sites;

  const ecrits: string[] = [];
  const requetes: D1PreparedStatement[] = [];
  for (const [site, cookies] of Object.entries(sites)) {
    if (cookies.length === 0) {
      requetes.push(env.DB.prepare("DELETE FROM cookies WHERE site = ?").bind(site));
      continue;
    }
    const donnees = await chiffrer(cookies, env);
    requetes.push(
      env.DB.prepare(
        "INSERT INTO cookies (site, data, updated_at) VALUES (?, ?, datetime('now')) " +
        "ON CONFLICT(site) DO UPDATE SET data = excluded.data, updated_at = datetime('now')"
      ).bind(site, donnees)
    );
    ecrits.push(site);
  }
  if (requetes.length > 0) {
    await env.DB.batch(requetes);
  }
  const ligne = await env.DB.prepare("SELECT MAX(updated_at) AS updated_at FROM cookies")
    .first<{ updated_at: string | null }>();
  return json({ sites: ecrits, updated_at: ligne?.updated_at ?? null });
}

/** Efface toutes les sessions sauvegardées (déconnexion de toutes les installations). */
async function supprimerCookies(env: Env): Promise<Response> {
  await env.DB.prepare("DELETE FROM cookies").run();
  return json({ message: "Sessions effacées" });
}

/** Liste publique des routes, utile pour vérifier le déploiement. */
function routeIndex(): Response {
  return json({
    service: "mon-api",
    routes: [
      "GET  /                  — liste des routes (public)",
      "GET  /api              — liste des routes (public)",
      "GET  /api/health       — état du service (public)",
      "GET  /api/items        — liste paginée (clé requise)",
      "GET  /api/items/:id    — un élément (clé requise)",
      "POST /api/items        — créer un élément (clé requise)",
      "PUT  /api/items/:id    — modifier un élément (clé requise)",
      "DELETE /api/items/:id  — supprimer un élément (clé requise)",
      "GET  /api/cookies      — cookies de session par site (clé requise)",
      "PUT  /api/cookies      — enregistrer les cookies (clé requise)",
      "DELETE /api/cookies    — effacer toutes les sessions (clé requise)",
    ],
  });
}

/** Aiguillage des routes, sans les en-têtes CORS ajoutés après coup. */
async function aiguiller(requete: Request, env: Env): Promise<Response> {
  try {
    const url = new URL(requete.url);
    const chemin = url.pathname.replace(/\/+$/, "") || "/";

    // Prévol CORS : aucune vérification de clé, aucune origine par défaut.
    if (requete.method === "OPTIONS") {
      const entetes = entetesCors(requete, env);
      return new Response(null, {
        status: Object.keys(entetes).length > 0 ? 204 : 403,
        headers: entetes,
      });
    }

    // Routes publiques.
    if (chemin === "/" || chemin === "/api") {
      if (requete.method !== "GET") return nonAutorise();
      return routeIndex();
    }
    if (chemin === "/api/health") {
      if (requete.method !== "GET") return nonAutorise();
      return json({ status: "ok" });
    }

    // Toutes les routes /api/items exigent la clé, y compris les méthodes inattendues.
    if (chemin === "/api/items" || chemin.startsWith("/api/items/")) {
      const refus = verifierCle(requete, env);
      if (refus) return refus;

      if (chemin === "/api/items") {
        if (requete.method === "GET") return await lister(requete, env);
        if (requete.method === "POST") return await creer(requete, env);
        return nonAutorise();
      }

      const correspondance = chemin.match(/^\/api\/items\/([^/]+)$/);
      if (!correspondance) return erreur(404, "Route inconnue");
      const id = identifiant(correspondance[1]);
      if (id === null) return erreur(400, "Identifiant invalide");

      if (requete.method === "GET") return await lireUn(id, env);
      if (requete.method === "PUT") return await modifier(id, requete, env);
      if (requete.method === "DELETE") return await supprimer(id, env);
      return nonAutorise();
    }

    // Cookies de session : mêmes clé et en-têtes que /api/items, table dédiée.
    if (chemin === "/api/cookies" || chemin.startsWith("/api/cookies/")) {
      const refus = verifierCle(requete, env);
      if (refus) return refus;
      if (chemin !== "/api/cookies") return erreur(404, "Route inconnue");
      if (requete.method === "GET") return await lireCookies(env);
      if (requete.method === "PUT") return await ecrireCookies(requete, env);
      if (requete.method === "DELETE") return await supprimerCookies(env);
      return nonAutorise();
    }

    return erreur(404, "Route inconnue");
  } catch (cause) {
    // Aucun secret n'est journalisé : seulement le type de l'erreur.
    console.error("Erreur interne du Worker :", cause instanceof Error ? cause.message : "inconnue");
    return erreur(500, "Erreur interne du serveur");
  }
}

export default {
  async fetch(requete: Request, env: Env): Promise<Response> {
    const reponse = await aiguiller(requete, env);
    const entetes = entetesCors(requete, env);
    if (Object.keys(entetes).length === 0) return reponse;
    const fusion = new Response(reponse.body, reponse);
    for (const [cle, valeur] of Object.entries(entetes)) fusion.headers.set(cle, valeur);
    return fusion;
  },
};
