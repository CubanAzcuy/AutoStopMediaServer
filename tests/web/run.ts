// The web app's sign-in and Home in a headless Chrome, against local stand-ins for Jellyfin, a Plex server and plex.tv. All data is made up
// and no call leaves this computer.
//
//   SWIFT_MULTIPLATFORM_LOCAL=… deno run -A --unstable-no-legacy-abort tests/web/run.ts --site FOLDER
//
// FOLDER is the packaged WebProof (see README.md). The driver for Chrome is the web UI package's.
const local = Deno.env.get("SWIFT_MULTIPLATFORM_LOCAL");
const at = Deno.args.indexOf("--site");
if (!local || at < 0) {
  console.error("SWIFT_MULTIPLATFORM_LOCAL=… deno run -A tests/web/run.ts --site FOLDER");
  Deno.exit(2);
}
const site = await Deno.realPath(Deno.args[at + 1]);
const { Chrome } = await import(`file://${local}/swift-multiplatform-web/BrowserTests/lib/chrome.ts`);
const { serve } = await import(`file://${local}/swift-multiplatform-web/BrowserTests/lib/server.ts`);

const NAME = "viewer", PASSWORD = "made-up-password", TOKEN = "made-up-token-4711", PLEX_TOKEN = "made-up-plex-token-4712";
const STORAGE = "gives.robert.hourglass.";

// ---- The stand-ins. A real Jellyfin and Plex answer a page's preflight and allow any origin unless set otherwise.
type Seen = { server: string; method: string; path: string; search: string; authorization: string };
const seen: Seen[] = [];

function standIn(server: string, answer: (request: Request, url: URL) => Promise<Response | unknown> | Response | unknown) {
  return Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request: Request) => {
    const url = new URL(request.url);
    seen.push({ server, method: request.method, path: url.pathname, search: url.search,
                authorization: request.headers.get("authorization") ?? request.headers.get("x-plex-token") ?? "" });
    const cors = { "access-control-allow-origin": "*" };
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: {
        ...cors,
        "access-control-allow-headers": request.headers.get("access-control-request-headers") ?? "",
        "access-control-allow-methods": request.headers.get("access-control-request-method") ?? "",
      } });
    }
    const made = await answer(request, url);
    if (made instanceof Response) {
      for (const [name, value] of Object.entries(cors)) made.headers.set(name, value);
      return made;
    }
    return new Response(JSON.stringify(made), { headers: { ...cors, "content-type": "application/json" } });
  });
}

const item = (number: number, name: string) => ({
  Id: `0000000000000000000000000000000${number}`, Name: name, Type: "Movie", ProductionYear: 2011, ImageTags: { Primary: "tag" },
});
const jellyfin = standIn("jellyfin", async (request, url) => {
  const signedIn = (request.headers.get("authorization") ?? "").includes(`Token="${TOKEN}"`);
  if (url.pathname === "/System/Info/Public") return { ServerName: "Attic", Version: "10.10.0" };
  if (url.pathname === "/Users/AuthenticateByName") {
    const body = await request.json();
    if (body.Username !== NAME || body.Pw !== PASSWORD) return new Response(null, { status: 401 });
    return { User: { Id: "000000000000000000000000000000aa", Name: NAME }, AccessToken: TOKEN };
  }
  if (!signedIn) return new Response(null, { status: 401 });
  if (url.pathname === "/UserViews") return { Items: [{ Id: "000000000000000000000000000000bb", Name: "Films", CollectionType: "movies" }] };
  if (url.pathname === "/UserItems/Resume") return { Items: [item(1, "The Paper Lantern")] };
  if (url.pathname === "/Items/Latest") return [item(2, "Harbour Lights")];
  if (url.pathname === "/Items") return { Items: [item(3, "Night Ferry")] };
  return new Response(null, { status: 404 });
});

/// An 8 by 8 picture of one colour (ff336699), as a PNG.
const png = Uint8Array.from(atob("iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAEklEQVR4nGMwTpv5Hx9mGBkKAANgjEGjBwqvAAAAAElFTkSuQmCC"), (c) => c.charCodeAt(0));
const picture = () => new Response(png, { headers: { "content-type": "image/png" } });

const container = (content: Record<string, unknown>) => ({ MediaContainer: content });
const plexMovie = (key: string, title: string) => ({ ratingKey: key, type: "movie", title, year: 2011, thumb: `/library/metadata/${key}/thumb/1` });
const plex = standIn("plex", (request, url) => {
  if (url.pathname === "/identity") return container({ machineIdentifier: "machine-placeholder", version: "1.41.0" });
  if (request.headers.get("x-plex-token") !== PLEX_TOKEN) return new Response(null, { status: 401 });
  if (/\/thumb\/1$/.test(url.pathname)) return picture();
  if (url.pathname === "/moved") return new Response(null, { status: 302, headers: { location: `${address(elsewhere)}/stolen` } });
  if (url.pathname === "/library/sections") return container({ Directory: [{ key: "1", title: "Films", type: "movie" }] });
  if (url.pathname === "/library/onDeck") return container({ Metadata: [plexMovie("101", "Low Tide")] });
  if (url.pathname === "/library/recentlyAdded") return container({ Metadata: [plexMovie("102", "Glass Orchard")] });
  if (url.pathname === "/library/sections/1/all") return container({ Metadata: [plexMovie("103", "Quiet Mill")] });
  return new Response(null, { status: 404 });
});

let approved = false;
const plexTv = standIn("plex.tv", (_, url) => {
  if (url.pathname === "/api/v2/pins") return { id: 42, code: "WXYZ", authToken: null };
  if (url.pathname === "/api/v2/pins/42") return { id: 42, code: "WXYZ", authToken: approved ? PLEX_TOKEN : null };
  if (url.pathname === "/api/v2/user") return { id: 7, username: NAME, title: "Viewer" };
  if (url.pathname === "/api/v2/resources") {
    return [{ name: "Loft", clientIdentifier: "server-placeholder", provides: "server", owned: true, accessToken: PLEX_TOKEN,
              connections: [{ protocol: "http", address: "127.0.0.1", port: plex.addr.port, uri: address(plex), local: true, relay: false }] }];
  }
  return new Response(null, { status: 404 });
});

const address = (server: Deno.HttpServer<Deno.NetAddr>) => `http://127.0.0.1:${server.addr.port}`;

// Another server that no token is for: it has a picture of its own, and is where the Plex stand-in redirects to.
const elsewhere = standIn("elsewhere", () => picture());

// Addresses that redirect to the Jellyfin stand-in: one says so to a page, one answers as a plain web server does.
const redirected: string[] = [];
function redirecting(allowsPages: boolean) {
  return Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, (request: Request) => {
    const url = new URL(request.url);
    redirected.push(url.pathname);
    const headers: Record<string, string> = allowsPages ? { "access-control-allow-origin": "*" } : {};
    if (allowsPages && request.method === "OPTIONS") {
      headers["access-control-allow-headers"] = request.headers.get("access-control-request-headers") ?? "";
      return new Response(null, { status: 204, headers });
    }
    headers.location = address(jellyfin) + url.pathname;
    return new Response(null, { status: 301, headers });
  });
}
const moved = redirecting(true), bare = redirecting(false);

// A server that answers as Jellyfin does until the sign-in, which it redirects with the status of the moment; a browser sends the password
// again after a 307 or 308. `seen` has whatever reaches the server it leads to.
const passwordTarget = standIn("password-target", () => new Response(null, { status: 404 }));
let signInStatus = 307;
const passwordMoves = standIn("password-moves", (_, url) => {
  if (url.pathname === "/System/Info/Public") return { ServerName: "Shed", Version: "10.10.0" };
  return new Response(null, { status: signInStatus, headers: { location: address(passwordTarget) + url.pathname } });
});

// ---- The program. ICU comes only with the whole of Foundation, and is most of the download: see tests/ui/WebImportsTests.swift for the file.
if (new TextDecoder("latin1").decode(await Deno.readFile(`${site}/WebApp.wasm`)).includes("_FoundationICU")) {
  console.error("FAILED: the web build links the whole of Foundation (ICU). Some file or package it compiles says `import Foundation`.");
  Deno.exit(1);
}

// ---- The page.
const files = serve({ app: site });
const chrome = await Chrome.launch();
const page = await chrome.page();
// plex.tv is a fixed address in the app: in this page it is the stand-in.
await page.beforeLoad(`{
  const real = window.fetch.bind(window);
  window.fetch = (input, init) => real(String(input).replace("https://plex.tv", ${JSON.stringify(address(plexTv))}), init);
}`);

type Report = { decoded: string; resumed: boolean; signedIn: boolean; panel: string; wentTo: string; home: string; keys: Record<string, boolean> };
const report = async (): Promise<Report> => JSON.parse(await page.eval("window.hourglass.report()"));
const run = (command: string, argument = "") => page.eval((c: string, a: string) => (window as any).hourglass.run(c, a), command, argument);

async function until(holds: (report: Report) => boolean, what: string): Promise<Report> {
  const end = Date.now() + 10000;
  for (;;) {
    const now = await report();
    if (holds(now)) return now;
    if (Date.now() > end) throw new Error(`timed out waiting for ${what}. Last: ${JSON.stringify(now)}`);
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

async function visit() {
  await page.goto(`${files.url}app/index.html`);
  await page.waitFor("window.hourglass", "the app", 60000);
  return await until((r) => r.resumed, "the last session to be looked for");
}

/// Everything the app has in the browser: localStorage, and every record of its IndexedDB databases.
const stored = () => page.eval(`(async () => {
  const found = {};
  for (let i = 0; i < localStorage.length; i++) found[localStorage.key(i)] = localStorage.getItem(localStorage.key(i));
  for (const { name } of await indexedDB.databases()) {
    const db = await new Promise((r) => { const open = indexedDB.open(name); open.onsuccess = () => r(open.result); });
    for (const table of db.objectStoreNames) {
      const store = db.transaction(table).objectStore(table);
      const ask = (request) => new Promise((r) => request.onsuccess = () => r(request.result));
      const [keys, values] = await Promise.all([ask(store.getAllKeys()), ask(store.getAll())]);
      keys.forEach((key, i) => found[name + "/" + key] = values[i]);
    }
    db.close();
  }
  return found;
})()`) as Promise<Record<string, string>>;

const failures: string[] = [];
let checks = 0;
function check(holds: boolean, what: string) {
  checks++;
  if (!holds) failures.push(what);
  console.log(`${holds ? "ok  " : "FAIL"} ${what}`);
}

// The page's icons are there and are pictures.
await visit();
const icons = await page.eval(`Promise.all([...document.querySelectorAll('link[rel$="icon"]')].map(async (link) => {
  const answer = await fetch(link.href);
  return answer.ok && (await createImageBitmap(await answer.blob())).width > 0;
}))`) as boolean[];
check(icons.length === 3 && icons.every(Boolean), "the page's three icon links load pictures");

async function jellyfinSignIn(password: string) {
  await run("name", NAME);
  await run("password", password);
  await run("signIn");
}

try {
  let now = await visit();
  check(!now.signedIn, "a new browser is signed out");
  check(Object.values(now.keys).every((has) => !has), "no outside service has a key: " + JSON.stringify(now.keys));

  await run("add");
  await run("kind", "jellyfin");
  await until((r) => r.panel.startsWith("searching") || r.panel.startsWith("enterAddress") || r.panel.startsWith("serversFound"), "the search");
  now = await until((r) => r.panel.startsWith("enterAddress"), "the address field, since a page can't find servers");
  await run("address", "http://127.0.0.1:1");
  await run("connect");
  now = await until((r) => r.panel.startsWith("enterAddress") && !r.panel.includes("error: nil"), "a wrong address to be refused");
  check(/error: Optional\(".+"\)/.test(now.panel), "a wrong address says why: " + now.panel);

  for (const [server, says, what] of [
    [moved, "redirects to another address. Enter the final address", "an address that redirects is named as one"],
    [bare, "If that address redirects", "a redirect a page isn't told of leaves the hint"],
  ] as const) {
    const before = redirected.length;
    await run("address", address(server));
    await run("connect");
    now = await until((r) => r.panel.includes(says), what);
    check(redirected.length > before && now.panel.startsWith("enterAddress"), `${what}: ${now.panel}`);
  }
  check(!seen.some((call) => call.server === "jellyfin"), "and no redirect was followed to the server it leads to");

  for (const status of [307, 308]) {
    signInStatus = status;
    const before = seen.filter((call) => call.server === "password-moves" && call.path === "/Users/AuthenticateByName" && call.method === "POST").length;
    await run("address", address(passwordMoves));
    await run("connect");
    await until((r) => r.panel.startsWith("signInPassword"), "the name and password");
    await jellyfinSignIn(PASSWORD);
    now = await until((r) => r.panel.startsWith("signInPassword") && !r.panel.includes("error: nil"), "the redirected sign-in to be refused");
    const sent = seen.filter((call) => call.server === "password-moves" && call.path === "/Users/AuthenticateByName" && call.method === "POST").length;
    const caught = seen.filter((call) => call.server === "password-target").length;
    check(sent === before + 1 && caught === 0, `a ${status} at the password sign-in: nothing reaches the other server (${caught})`);
    check(now.panel.includes("redirects to another address"), `and the ${status} is named: ${now.panel}`);
    await run("back");
    await until((r) => r.panel.startsWith("enterAddress"), "the address field again");
  }

  await run("address", address(jellyfin));
  await run("connect");
  await until((r) => r.panel.startsWith("signInPassword"), "the name and password");
  await jellyfinSignIn("wrong");
  now = await until((r) => r.panel.startsWith("signInPassword") && !r.panel.includes("error: nil"), "a wrong password to be refused");
  check(!now.signedIn && /error: Optional\(".+"\)/.test(now.panel), "a wrong password says why and signs nobody in");
  check(!Object.values(await stored()).join().includes(TOKEN), "and nothing is saved for it");

  await jellyfinSignIn(PASSWORD);
  now = await until((r) => r.signedIn && r.wentTo.includes("goTo"), "to be signed in");
  check(now.signedIn, "the right password signs in");
  await run("home");
  now = await until((r) => r.home.startsWith("rows"), "Home's rows");
  check(now.home.includes("The Paper Lantern") && now.home.includes("Harbour Lights"), "Home shows the server's rows");
  const pictures = now.home.match(/http:\/\/[^"]+/g) ?? [];
  check(pictures.length > 0 && pictures.every((url) => !url.includes(TOKEN) && !url.toLowerCase().includes("api_key")),
        `no token in ${pictures.length} picture addresses`);
  let kept = await stored();
  check(Object.keys(kept).length > 0 && Object.keys(kept).every((key) => key.startsWith(STORAGE) || key.startsWith(STORAGE.slice(0, -1) + "/")), "what is kept is under the app's name");
  check(Object.values(kept).join().includes(TOKEN) && !Object.values(kept).join().includes(PASSWORD), "the token is kept, the password is not");

  now = await visit();
  check(now.signedIn, "a reload stays signed in");

  await run("signOut");
  await until((r) => !r.signedIn, "to be signed out");
  await page.waitFor("true");
  kept = await stored();
  for (let i = 0; i < 100 && Object.keys(kept).length; i++) kept = await stored();
  check(Object.keys(kept).length === 0, "signing out clears the browser: " + JSON.stringify(Object.keys(kept)));
  now = await visit();
  check(!now.signedIn, "and a reload stays signed out");

  // Plex: the account first (plex.tv), then its servers.
  await run("add");
  await run("kind", "plex");
  now = await until((r) => r.panel.includes("WXYZ"), "the code for plex.tv/link");
  check(!now.signedIn, "the code is shown before anyone is signed in");
  approved = true;
  now = await until((r) => r.panel.startsWith("accountServers") || r.signedIn, "the account's servers");
  if (!now.signedIn) {
    await run("tick", "Loft");
    await run("connectTicked");
  }
  now = await until((r) => r.signedIn, "to be signed in to Plex");
  await run("home");
  now = await until((r) => r.home.startsWith("rows"), "Home's rows from Plex");
  check(now.home.includes("Low Tide") && now.home.includes("Glass Orchard"), "Home shows the Plex server's rows");
  const plexPictures = now.home.match(/http:\/\/[^"]+/g) ?? [];
  check(plexPictures.every((url) => !url.includes(PLEX_TOKEN)), `no token in ${plexPictures.length} Plex picture addresses`);

  // Pictures: with the token to the Plex server alone, without it elsewhere, and what a picture that can't be had looks like.
  const image = (label: string) => `document.querySelector('img[alt="${label}"]')`;
  const loaded = (label: string) => page.waitFor(`${image(label)}?.complete && ${image(label)}.naturalWidth > 0`, `the picture ${label}`);
  const asked = (server: string, path: string) => seen.filter((one) => one.server === server && one.path === path && one.method === "GET");
  const thumb = "/library/metadata/101/thumb/1";
  await run("show", address(plex) + thumb);
  await loaded("picture 0");
  check((await page.eval(`${image("picture 0")}.src`) as string).startsWith("blob:"), "a Plex picture is shown from an address of the page's own");
  check(asked("plex", thumb).some((one) => one.authorization === PLEX_TOKEN), "and was asked for with the token in a header");
  await run("show", address(elsewhere) + "/public.png");
  await loaded("picture 1");
  check(asked("elsewhere", "/public.png").every((one) => one.authorization === ""), "another server's picture is asked for without it");
  await run("show", address(plex) + "/missing.png");
  await page.waitFor(`[...document.querySelectorAll("*")].some((e) => getComputedStyle(e).backgroundColor === "rgb(255, 0, 0)")`,
                     "what stands for a picture that failed");
  check(await page.eval(`${image("picture 2")} === null || ${image("picture 2")}.naturalWidth === 0`) as boolean, "a failed picture shows the error's colour");
  await run("show", address(plex) + "/moved");
  for (let i = 0; i < 200 && !asked("plex", "/moved").length; i++) await page.settle();
  await run("decode", address(plex) + "/moved");
  await until((r) => r.decoded === "failed", "a redirected picture to be given up");
  check(asked("plex", "/moved").length > 0 && !seen.some((one) => one.server === "elsewhere" && one.path === "/stolen"),
        "a redirect from the Plex server is not followed to another host");
  await run("made");
  await loaded("made");
  check(await page.eval(`${image("made")}.naturalWidth === 16`) as boolean, "a picture made of pixels is shown");
  await run("decode", address(plex) + thumb);
  now = await until((r) => r.decoded.startsWith("8x8"), "the Plex picture decoded");
  check(now.decoded === "8x8 ff336699", "decoded to its pixels: " + now.decoded);
  await loaded("decoded");
  await run("decode", address(elsewhere) + "/public.png");
  now = await until((r) => r.decoded.startsWith("8x8"), "the public picture decoded");
  check(now.decoded === "8x8 ff336699", "and one without a token: " + now.decoded);
  check(seen.every((one) => one.server === "plex" || one.server === "plex.tv" || one.authorization !== PLEX_TOKEN), "the Plex token reached no server but the Plex one and plex.tv");
  const kept0 = await page.eval(`${image("picture 0")}.src`) as string;
  const readable = (url: string) => page.eval(async (u: string) => { try { await (await fetch(u)).blob(); return true; } catch { return false; } }, url);
  check(await readable(kept0) as boolean, "the fetched picture is in the cache");

  // The font: the app's file is loaded, used, and changes what is drawn.
  await page.waitFor(`[...document.fonts].some((face) => face.status === "loaded")`, "the app's font");
  const font = await page.eval(`(() => {
    const text = [...document.querySelectorAll("*")].filter((e) => e.textContent === "Hamburgefonstiv 0123").at(-1);
    const family = getComputedStyle(text).fontFamily, canvas = document.createElement("canvas").getContext("2d");
    const width = (name) => { canvas.font = "32px " + name; return canvas.measureText(text.textContent).width; };
    const faces = [...document.fonts].filter((face) => face.status === "loaded").map((face) => face.family);
    return { family, faces, own: width(family), plain: width("system-ui") };
  })()`) as { family: string; faces: string[]; own: number; plain: number };
  check(font.faces.some((face) => font.family.includes(face.replaceAll('"', ""))) && Math.abs(font.own - font.plain) > 1,
        "the app's font is the one in use: " + JSON.stringify(font));
  await run("signOut");
  await until((r) => !r.signedIn, "to be signed out of Plex");
  for (let i = 0; i < 100 && await readable(kept0); i++) await page.settle();
  check(!(await readable(kept0)), "signing out lets go of the fetched pictures");
  kept = await stored();
  for (let i = 0; i < 100 && Object.keys(kept).length; i++) kept = await stored();
  check(Object.keys(kept).length === 0, "signing out of Plex clears the browser: " + JSON.stringify(Object.keys(kept)));

  check(seen.every((one) => !(one.path + one.search).includes(TOKEN) && !(one.path + one.search).includes(PLEX_TOKEN)),
        `no token in the ${seen.length} addresses asked`);
  // The refused address and password are the only errors expected in the console, and what the browser says of the redirects it
  // doesn't follow or tell the page of.
  const unexpected = page.errors.filter((text: string) => !/ERR_CONNECTION_REFUSED|ERR_UNSAFE_PORT|status of 401|status of 404|ERR_FAILED|ERR_FILE_NOT_FOUND|Failed to load resource|Fetch API cannot load|redirect/i.test(text)
    && !(text.includes(`${address(bare)}/`) && text.includes("blocked by CORS policy")));
  check(unexpected.length === 0, "nothing else went wrong in the page: " + unexpected.join(" | "));
  const everything = [...page.errors, ...page.warnings, ...page.log].join("\n");
  check(![TOKEN, PLEX_TOKEN, PASSWORD].some((secret) => everything.includes(secret)), "no token or password in the console");
} catch (error) {
  failures.push(String(error));
  console.log("FAIL", String(error));
  console.log(page.errors.slice(-10).join("\n"));
  console.log(JSON.stringify(seen.slice(-10)));
} finally {
  await chrome.close();
  await files.close();
  await Promise.all([jellyfin.shutdown(), plex.shutdown(), plexTv.shutdown(), moved.shutdown(), bare.shutdown(), elsewhere.shutdown(),
                     passwordMoves.shutdown(), passwordTarget.shutdown()]);
}
console.log(`${checks} checks, ${failures.length} failed`);
Deno.exit(failures.length ? 1 : 0);
