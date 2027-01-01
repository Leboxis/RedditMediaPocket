// Tests du Worker : authentification, validation, chiffrement des sessions.
// Exécutés par `node --test` (Node 22, types TypeScript retirés à la volée),
// sans dépendance supplémentaire : la D1 est remplacée par une base en mémoire.

import test from "node:test";
import assert from "node:assert/strict";

import worker, {
  chiffrer,
  dechiffrer,
  egalConstant,
  reinitialiserTentatives,
  validerSites,
  cookieValide,
} from "../src/worker.ts";

const CLE = "cle-de-test-0123456789";

const COOKIE = {
  name: "reddit_session",
  value: "valeur-secrete",
  domain: ".reddit.com",
  path: "/",
  secure: true,
  httpOnly: true,
};

/** Faux D1 : juste ce que le Worker interroge, en mémoire. */
class FakeDB {
  constructor() {
    this.items = [];
    this.cookies = new Map();
    this.prochainId = 1;
  }

  prepare(sql) {
    return new FakeStatement(this, sql);
  }

  async first(sql, params) {
    if (sql.includes("COUNT(*) AS total FROM items")) return { total: this.items.length };
    if (sql.includes("SELECT * FROM items WHERE id = ?")) {
      return this.items.find((ligne) => ligne.id === params[0]) ?? null;
    }
    if (sql.startsWith("INSERT INTO items")) {
      const ligne = {
        id: this.prochainId++,
        type: params[0],
        name: params[1],
        description: params[2],
        data: params[3],
        created_at: "2026-01-01 00:00:00",
        updated_at: null,
      };
      this.items.push(ligne);
      return ligne;
    }
    if (sql.startsWith("UPDATE items SET")) {
      const ligne = this.items.find((element) => element.id === params[4]);
      if (!ligne) return null;
      ligne.name = params[0];
      ligne.type = params[1];
      ligne.description = params[2];
      ligne.data = params[3];
      return ligne;
    }
    if (sql.includes("MAX(updated_at)")) {
      return { updated_at: this.cookies.size ? "2026-01-01 00:00:00" : null };
    }
    throw new Error(`requête first inattendue : ${sql}`);
  }

  async all(sql) {
    if (sql.includes("SELECT * FROM items")) {
      return [...this.items].sort((a, b) => b.id - a.id);
    }
    if (sql.includes("SELECT site, data, updated_at FROM cookies")) {
      return [...this.cookies.entries()].map(([site, data]) => ({
        site,
        data,
        created_at: "2026-01-01 00:00:00",
        updated_at: "2026-01-01 00:00:00",
      }));
    }
    throw new Error(`requête all inattendue : ${sql}`);
  }

  async run(sql, params) {
    if (sql === "DELETE FROM items WHERE id = ?") {
      const avant = this.items.length;
      this.items = this.items.filter((ligne) => ligne.id !== params[0]);
      return avant - this.items.length;
    }
    if (sql === "DELETE FROM cookies WHERE site = ?") {
      return this.cookies.delete(params[0]) ? 1 : 0;
    }
    if (sql === "DELETE FROM cookies") {
      const avant = this.cookies.size;
      this.cookies.clear();
      return avant;
    }
    if (sql.startsWith("INSERT INTO cookies")) {
      this.cookies.set(params[0], params[1]);
      return 1;
    }
    throw new Error(`requête run inattendue : ${sql}`);
  }

  async batch(statements) {
    const results = [];
    for (const statement of statements) {
      results.push(await statement.run());
    }
    return results;
  }
}

class FakeStatement {
  constructor(db, sql) {
    this.db = db;
    this.sql = sql;
    this.params = [];
  }

  bind(...params) {
    this.params = params;
    return this;
  }

  first() {
    return this.db.first(this.sql, this.params);
  }

  async all() {
    return { results: await this.db.all(this.sql) };
  }

  async run() {
    return { meta: { changes: await this.db.run(this.sql, this.params) } };
  }
}

function environnement() {
  return { DB: new FakeDB(), API_KEY: CLE };
}

function requete(chemin, options = {}) {
  const entetes = new Headers(options.headers ?? {});
  return new Request(`https://exemple.workers.dev${chemin}`, { ...options, headers: entetes });
}

function avecCle(chemin, options = {}) {
  const entetes = { ...(options.headers ?? {}), "X-API-Key": CLE };
  return requete(chemin, { ...options, headers: entetes });
}

test("la route de santé répond sans clé", async () => {
  const reponse = await worker.fetch(requete("/api/health"), environnement());
  assert.equal(reponse.status, 200);
  assert.deepEqual(await reponse.json(), { status: "ok" });
});

test("une route inconnue répond 404", async () => {
  const reponse = await worker.fetch(avecCle("/api/inconnue"), environnement());
  assert.equal(reponse.status, 404);
});

test("sans clé, la liste est refusée", async () => {
  reinitialiserTentatives();
  const reponse = await worker.fetch(requete("/api/items"), environnement());
  assert.equal(reponse.status, 401);
});

test("une clé de même longueur mais différente est refusée", async () => {
  reinitialiserTentatives();
  const reponse = await worker.fetch(
    requete("/api/items", { headers: { "X-API-Key": "cle-de-test-0123456780" } }),
    environnement()
  );
  assert.equal(reponse.status, 401);
});

test("avec la clé, la liste répond et mappe les lignes", async () => {
  reinitialiserTentatives();
  const env = environnement();
  await env.DB.first("INSERT INTO items (type, name, description, data) VALUES (?, ?, ?, ?)", [
    "suivi",
    "suivis",
    null,
    JSON.stringify({ comptes: ["leboxis"] }),
  ]);
  const reponse = await worker.fetch(avecCle("/api/items?limit=10"), env);
  assert.equal(reponse.status, 200);
  const corps = await reponse.json();
  assert.equal(corps.total, 1);
  assert.equal(corps.items[0].name, "suivis");
  assert.deepEqual(corps.items[0].data, { comptes: ["leboxis"] });
});

test("dix échecs d'affilée bloquent l'adresse une minute", async () => {
  reinitialiserTentatives();
  const env = environnement();
  for (let essai = 0; essai < 10; essai += 1) {
    const refus = await worker.fetch(
      requete("/api/items", { headers: { "X-API-Key": "mauvaise" } }),
      env
    );
    assert.equal(refus.status, 401);
  }
  const bloque = await worker.fetch(
    requete("/api/items", { headers: { "X-API-Key": CLE } }),
    env
  );
  assert.equal(bloque.status, 429);
  reinitialiserTentatives();
});

test("aucune origine CORS n'est autorisée par défaut", async () => {
  reinitialiserTentatives();
  const reponse = await worker.fetch(
    requete("/api/health", { headers: { Origin: "https://exemple.fr" } }),
    environnement()
  );
  assert.equal(reponse.headers.get("access-control-allow-origin"), null);
});

test("une origine configurée est renvoyée, et le prévol passe", async () => {
  const env = { ...environnement(), ALLOWED_ORIGIN: "https://exemple.fr" };
  const reponse = await worker.fetch(
    requete("/api/health", { headers: { Origin: "https://exemple.fr" } }),
    env
  );
  assert.equal(reponse.headers.get("access-control-allow-origin"), "https://exemple.fr");

  const prevol = await worker.fetch(
    requete("/api/items", { method: "OPTIONS", headers: { Origin: "https://exemple.fr" } }),
    env
  );
  assert.equal(prevol.status, 204);

  const refusee = await worker.fetch(
    requete("/api/items", { method: "OPTIONS", headers: { Origin: "https://autre.fr" } }),
    env
  );
  assert.equal(refusee.status, 403);
});

test("le prévol sans origine configurée est refusé", async () => {
  const reponse = await worker.fetch(
    requete("/api/items", { method: "OPTIONS", headers: { Origin: "https://exemple.fr" } }),
    environnement()
  );
  assert.equal(reponse.status, 403);
});

test("créer un élément sans nom répond 400, avec nom répond 201", async () => {
  reinitialiserTentatives();
  const env = environnement();
  const refuse = await worker.fetch(
    avecCle("/api/items", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" }),
    env
  );
  assert.equal(refuse.status, 400);

  const cree = await worker.fetch(
    avecCle("/api/items", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: "suivis", type: "suivi" }),
    }),
    env
  );
  assert.equal(cree.status, 201);
  assert.equal((await cree.json()).name, "suivis");
});

test("un identifiant non numérique répond 400", async () => {
  reinitialiserTentatives();
  const env = environnement();
  assert.equal((await worker.fetch(avecCle("/api/items/abc"), env)).status, 400);
  assert.equal((await worker.fetch(avecCle("/api/items/123abc"), env)).status, 400);
});

test("les cookies écrits sont chiffrés au repos et relus en clair", async () => {
  reinitialiserTentatives();
  const env = environnement();
  const ecriture = await worker.fetch(
    avecCle("/api/cookies", {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ sites: { reddit: [COOKIE] } }),
    }),
    env
  );
  assert.equal(ecriture.status, 200);

  const stocke = env.DB.cookies.get("reddit");
  assert.ok(stocke, "la ligne doit exister");
  assert.ok(!stocke.includes("valeur-secrete"), "la valeur du cookie ne doit pas être en clair");
  const enveloppe = JSON.parse(stocke);
  assert.equal(enveloppe.v, 1);
  assert.equal(typeof enveloppe.iv, "string");
  assert.equal(typeof enveloppe.data, "string");

  const lecture = await worker.fetch(avecCle("/api/cookies"), env);
  assert.equal(lecture.status, 200);
  const corps = await lecture.json();
  assert.deepEqual(corps.sites.reddit, [COOKIE]);
});

test("une ligne héritée en clair reste lisible", async () => {
  reinitialiserTentatives();
  const env = environnement();
  env.DB.cookies.set("x", JSON.stringify([{ ...COOKIE, name: "auth_token", domain: ".x.com" }]));
  const lecture = await worker.fetch(avecCle("/api/cookies"), env);
  const corps = await lecture.json();
  assert.equal(corps.sites.x[0].name, "auth_token");
});

test("un site inconnu ou un cookie invalide est refusé", async () => {
  reinitialiserTentatives();
  const env = environnement();
  const siteInconnu = await worker.fetch(
    avecCle("/api/cookies", {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ sites: { tumblr: [COOKIE] } }),
    }),
    env
  );
  assert.equal(siteInconnu.status, 400);

  const cookieInvalide = await worker.fetch(
    avecCle("/api/cookies", {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ sites: { reddit: [{ name: "", domain: "" }] } }),
    }),
    env
  );
  assert.equal(cookieInvalide.status, 400);
  assert.equal(env.DB.cookies.size, 0);
});

test("la validation des sites refuse une liste trop longue", () => {
  const trop = Array.from({ length: 401 }, () => COOKIE);
  const resultat = validerSites({ sites: { reddit: trop } });
  assert.ok(resultat instanceof Response);
  assert.equal(resultat.status, 400);
});

test("la validation d'un cookie exige nom, domaine, chemin et valeur", () => {
  assert.equal(cookieValide(COOKIE), true);
  assert.equal(cookieValide({ ...COOKIE, path: undefined }), false);
  assert.equal(cookieValide({ ...COOKIE, expires: "demain" }), false);
  assert.equal(cookieValide(null), false);
});

test("la comparaison de clés est exacte, y compris sur les longueurs", () => {
  assert.equal(egalConstant(CLE, CLE), true);
  assert.equal(egalConstant(CLE, `${CLE}x`), false);
  assert.equal(egalConstant("", "a"), false);
  assert.equal(egalConstant("", ""), true);
});

test("le chiffrement fait un aller-retour et résiste à une autre clé", async () => {
  const env = environnement();
  const chiffre = await chiffrer([COOKIE], env);
  assert.deepEqual(await dechiffrer(chiffre, env), [COOKIE]);

  const autre = { DB: env.DB, API_KEY: "autre-cle-completement-differente" };
  assert.equal(await dechiffrer(chiffre, autre), null);
});

test("une enveloppe corrompue est ignorée au lieu de lever", async () => {
  const env = environnement();
  assert.equal(await dechiffrer("pas du json", env), null);
  assert.equal(await dechiffrer(JSON.stringify({ v: 1, iv: "??", data: "??" }), env), null);
});

test("un objet sites vide ne supprime pas les sessions existantes", async () => {
  reinitialiserTentatives();
  const env = environnement();
  env.DB.cookies.set("reddit", await chiffrer([COOKIE], env));
  const reponse = await worker.fetch(
    avecCle("/api/cookies", {
      method: "PUT",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ sites: {} }),
    }),
    env
  );
  assert.equal(reponse.status, 200);
  assert.equal(env.DB.cookies.has("reddit"), true);
});

test("une ligne cookie non-tableau est normalisée en liste vide", async () => {
  reinitialiserTentatives();
  const env = environnement();
  env.DB.cookies.set("reddit", JSON.stringify({ pas: "une liste" }));
  const lecture = await worker.fetch(avecCle("/api/cookies"), env);
  assert.equal(lecture.status, 200);
  const corps = await lecture.json();
  assert.deepEqual(corps.sites.reddit, []);
});

test("la validation d'un cookie vérifie aussi les champs optionnels", () => {
  assert.equal(cookieValide({ ...COOKIE, version: 1, comment: null, portList: [443] }), true);
  assert.equal(cookieValide({ ...COOKIE, version: "1" }), false);
  assert.equal(cookieValide({ ...COOKIE, portList: [0] }), false);
  assert.equal(cookieValide({ ...COOKIE, comment: 42 }), false);
});

test("un corps UTF-8 dépassant 1 Mo en octets répond 413", async () => {
  reinitialiserTentatives();
  const env = environnement();
  const tropGrand = JSON.stringify({ name: "é".repeat(600_000) });
  const reponse = await worker.fetch(
    avecCle("/api/items", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: tropGrand,
    }),
    env
  );
  assert.equal(reponse.status, 413);
});

test("une page hors entier sûr retombe proprement sur la page 1", async () => {
  reinitialiserTentatives();
  const env = environnement();
  const reponse = await worker.fetch(avecCle("/api/items?page=99999999999999999999"), env);
  assert.equal(reponse.status, 200);
  const corps = await reponse.json();
  assert.equal(corps.page, 1);
});
