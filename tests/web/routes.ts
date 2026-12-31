// The whole web app in a headless Chrome: every screen is still there after the page is reloaded, or its address is opened in a
// new tab. A local stand-in for Jellyfin with made-up films; no call leaves this computer.
//
//   SWIFT_MULTIPLATFORM_LOCAL=… deno run -A tests/web/routes.ts --site FOLDER [--webkit]
//
// --webkit: in Apple's web engine (Safari's) instead of Chrome.
// FOLDER is the packaged WebApp (`swift package js --product WebApp`, platform/web/index.html and fonts beside it, `web-page`,
// `web-video-page`). The driver for Chrome is the web UI package's.
const local = Deno.env.get("SWIFT_MULTIPLATFORM_LOCAL");
const at = Deno.args.indexOf("--site");
if (!local || at < 0) {
  console.error("SWIFT_MULTIPLATFORM_LOCAL=… deno run -A tests/web/routes.ts --site FOLDER");
  Deno.exit(2);
}
const site = await Deno.realPath(Deno.args[at + 1]);
const { Chrome } = await import(`file://${local}/swift-multiplatform-web/BrowserTests/lib/chrome.ts`);
const { WebKit } = await import("./webkit/webkit.ts");
const inWebKit = Deno.args.includes("--webkit");
const { serve } = await import(`file://${local}/swift-multiplatform-web/BrowserTests/lib/server.ts`);

const NAME = "viewer", PASSWORD = "made-up-password", TOKEN = "made-up-token-4711";
const id = (n: number) => String(10 + n).padStart(32, "0");
const films = ["The Paper Lantern", "Harbour Lights", "Night Ferry"].map((name, n) => ({
  Id: id(n), Name: name, Type: "Movie", ProductionYear: 2011, RunTimeTicks: 1200000000, ImageTags: {},
  MediaSources: [{ Id: id(n), Container: "mkv", MediaStreams: [{ Type: "Video", Codec: "h264", Width: 1280, Height: 720, Index: 0 },
    { Type: "Audio", Codec: "aac", Channels: 2, Language: "eng", Index: 1, IsDefault: true }] }],
  UserData: {},
}));
const show = { Id: id(20), Name: "The Long Way Home", Type: "Series", ProductionYear: 2014, ImageTags: {}, UserData: {} };
const result = (items: unknown[]) => ({ Items: items, TotalRecordCount: items.length });

const cors = { "access-control-allow-origin": "*" };
const json = (value: unknown) => new Response(JSON.stringify(value), { headers: { ...cors, "content-type": "application/json" } });
const asked = new Set<string>();
const jellyfin = Deno.serve({ hostname: "127.0.0.1", port: 0, onListen: () => {} }, async (request) => {
  const url = new URL(request.url);
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: { ...cors,
      "access-control-allow-headers": request.headers.get("access-control-request-headers") ?? "",
      "access-control-allow-methods": request.headers.get("access-control-request-method") ?? "" } });
  }
  const path = url.pathname.replace(/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/g, (guid) => guid.replaceAll("-", ""));
  if (path === "/System/Info/Public") return json({ ServerName: "Attic", Version: "10.10.0" });
  if (path === "/Users/AuthenticateByName") {
    const body = await request.json();
    if (body.Username !== NAME || body.Pw !== PASSWORD) return new Response(null, { status: 401, headers: cors });
    return json({ User: { Id: "000000000000000000000000000000aa", Name: NAME }, AccessToken: TOKEN });
  }
  if (!(request.headers.get("authorization") ?? "").includes(`Token="${TOKEN}"`)) return new Response(null, { status: 401, headers: cors });
  if (path === "/UserViews") {
    return json(result([{ Id: id(60), Name: "Films", CollectionType: "movies" }, { Id: id(61), Name: "Series", CollectionType: "tvshows" }]));
  }
  if (path === "/UserItems/Resume") return json(result(films.slice(0, 1)));
  if (path === "/Items/Latest") return json(films.slice(1));
  if (path === "/Items") return json(result((url.searchParams.get("includeItemTypes") ?? "").includes("Series") ? [show] : films));
  const one = films.find((film) => path === `/Items/${film.Id}`);
  if (one) return json(one);
  // Playback: streams that aren't there (the copying one, then the converted one), so the player says it couldn't play.
  if (path.endsWith("/PlaybackInfo")) {
    const copies = (await request.json()).AllowVideoStreamCopy !== false;
    return json({ PlaySessionId: "made-up", MediaSources: [{ Id: id(0), Container: "mkv", SupportsDirectPlay: false,
      SupportsTranscoding: true, TranscodingUrl: `/videos/${copies ? "missing" : "missing-too"}/master.m3u8`, TranscodingSubProtocol: "hls",
      MediaStreams: films[0].MediaSources[0].MediaStreams }] });
  }
  if (path.startsWith("/videos/")) asked.add(path);
  if (path.startsWith("/Sessions/")) return new Response(null, { status: 204, headers: cors });
  return new Response(null, { status: 404, headers: cors });
});
const server = `http://127.0.0.1:${jellyfin.addr.port}`;

const files = serve({ app: site });
const app = `${files.url}app/index.html`;

let failures = 0, checks = 0;
function check(ok: unknown, what: string) {
  checks++;
  if (!ok) failures++;
  console.log(`${ok ? "ok  " : "FAIL"} ${what}`);
}
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

// deno-lint-ignore no-explicit-any
type Page = any;
const CONTROLS = `[...document.querySelectorAll("button,[role=button],[role=tab],input")]`;
const NAMED = `((e) => e.textContent || e.getAttribute("aria-label") || e.placeholder || "")`;
async function click(page: Page, name: string) {
  await page.waitFor(`${CONTROLS}.some((e) => ${NAMED}(e).includes(${JSON.stringify(name)}))`, `something called ${name}`, 60000);
  await page.eval(`(() => {
    document.querySelector("#drive")?.removeAttribute("id");
    const all = ${CONTROLS}, n = ${JSON.stringify(name)};
    (all.find((e) => ${NAMED}(e) === n) ?? all.find((e) => ${NAMED}(e).includes(n))).id = "drive";
  })()`);
  await page.click("#drive");
  await sleep(500);
}
/** What is on screen says `text`; the check says what was there instead. */
async function shows(page: Page, text: string, what: string) {
  try {
    await page.waitFor(`document.body.innerText.toLowerCase().includes(${JSON.stringify(text.toLowerCase())})`, text, 30000);
    check(true, what);
  } catch {
    check(false, `${what}: at ${await page.eval("location.hash")} it says ${JSON.stringify(String(await page.eval("document.body.innerText")).slice(0, 120))}`);
  }
}
async function reload(page: Page) {
  // Marked, to know the new page from the old one.
  await page.eval("window.old = true, setTimeout(() => location.reload(), 0)");
  await sleep(500);
  await page.waitFor("!window.old && document.querySelector('.smw-root')", "the page again", 60000);
}
async function signIn(page: Page) {
  await page.goto(app);
  await click(page, "Jellyfin");
  await page.waitFor("document.querySelector('input')", "the address field", 60000);
  await page.eval("document.querySelector('input').focus()");
  await page.send("Input.insertText", { text: server });
  await click(page, "Confirm");
  await page.waitFor("document.querySelectorAll('input').length > 1", "name and password", 60000);
  for (const [i, text] of [NAME, PASSWORD].entries()) {
    await page.eval(`document.querySelectorAll("input")[${i}].focus()`);
    await page.send("Input.insertText", { text });
  }
  await click(page, "Sign in");
}

const launch = () => inWebKit ? WebKit.launch() : Chrome.launch();
const chrome = await launch();
const fresh = await launch();
const end = setTimeout(async () => {
  console.log("FAIL the run took too long");
  await Promise.all([chrome.close(), fresh.close()]);
  Deno.exit(1);
}, 540_000);
try {
  const page = await chrome.page();
  await signIn(page);
  await shows(page, "Harbour Lights", "signed in, Home");

  await click(page, "The Paper Lantern");
  await shows(page, "2011", "a film's page");
  const titleAddress = await page.eval("location.href") as string;
  await reload(page);
  await shows(page, "The Paper Lantern", "a film's page after a reload");
  await page.eval("history.back()");
  await shows(page, "Harbour Lights", "and Back from it is Home");
  await page.eval("history.forward()");
  await shows(page, "2011", "and Forward the film again");

  await click(page, "Play");
  await shows(page, "Couldn't play", "the player (its streams are missing)");
  check(asked.size === 2, `it tried the stream that copies, then the converted one (${[...asked].join(", ")})`);
  await reload(page);
  await shows(page, "Couldn't play", "the player after a reload");
  await click(page, "Back");
  await shows(page, "2011", "and Back from it is the film");

  await page.eval("history.back()");
  await click(page, "Settings");
  await shows(page, "Switch account", "Settings");
  await reload(page);
  await shows(page, "Switch account", "Settings after a reload");

  await click(page, "Parental controls");
  await shows(page, "Set PIN", "Parental controls");
  await reload(page);
  await shows(page, "Set PIN", "Parental controls after a reload");
  await page.eval("history.back()");
  await shows(page, "Switch account", "and Back from it is Settings");

  await click(page, "Switch account");
  await shows(page, "Add server", "the accounts");
  await reload(page);
  await shows(page, "Add server", "the accounts after a reload");
  await click(page, "Add server");
  await shows(page, "Jellyfin", "adding a server");
  await reload(page);
  await shows(page, "Jellyfin", "adding a server after a reload");

  // The tabs along the top of Home.
  await page.goto(app);
  for (const [name, text] of [["Movies", "Night Ferry"], ["Shows", "The Long Way Home"], ["Search", "Type a title"]]) {
    await click(page, name);
    await shows(page, text, `the ${name} tab`);
    await reload(page);
    await shows(page, text, `the ${name} tab after a reload`);
  }

  // Another tab, same browser: the saved sign-in is there.
  for (const [address, text, what] of [
    [titleAddress, "The Paper Lantern", "a film's address in a new tab"],
    [`${app}#/home/settings`, "Switch account", "the settings' address in a new tab"],
    [`${app}#/home/settings/parental`, "Set PIN", "the parental controls' address in a new tab"],
  ]) {
    const tab = await chrome.page();
    await tab.goto(address);
    await shows(tab, text, what);
    await tab.send("Page.close").catch(() => {});
  }

  // A browser that never signed in: somewhere to sign in, not an empty page.
  for (const [address, what] of [[titleAddress, "a film's address"], [`${app}#/home/settings/parental`, "the parental controls' address"]]) {
    const stranger = await fresh.page();
    await stranger.goto(address);
    await shows(stranger, "Jellyfin", `${what}, signed out: a way in`);
    check(!String(await stranger.eval("document.body.innerText")).includes("Paper Lantern"), "and nothing of the library");
    await stranger.send("Page.close").catch(() => {});
  }
  if (inWebKit) await page.readErrors();
  check(page.errors.every((error: string) => !error.includes(TOKEN)), "no token in the console");
} catch (error) {
  check(false, `${error instanceof Error ? error.message : error}`);
} finally {
  clearTimeout(end);
  await Promise.all([chrome.close(), fresh.close()]);
  await files.close();
  await jellyfin.shutdown();
}
console.log(`${checks - failures}/${checks} checks passed`);
Deno.exit(failures ? 1 : 0);
