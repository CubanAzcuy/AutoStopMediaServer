// The part of the Chrome driver the tests use, on Apple's web engine (`driver.swift`), which every Mac has.
const source = new URL("./driver.swift", import.meta.url).pathname;

export class WebKit {
  #process: Deno.ChildProcess;
  #input: WritableStreamDefaultWriter<Uint8Array>;
  #waiting = new Map<number, { resolve: (v: string) => void; reject: (e: Error) => void }>();
  #last = 0;
  #tabs = 0;

  private constructor(binary: string, args: string[]) {
    this.#process = new Deno.Command(binary, { args, stdin: "piped", stdout: "piped", stderr: "null" }).spawn();
    this.#input = this.#process.stdin.getWriter();
    this.#read();
  }

  /** Each one is a browser of its own, with nothing saved; its tabs share what it saves. */
  static async launch(args: string[] = []): Promise<WebKit> {
    const binary = await Deno.makeTempFile({ prefix: "webkit-driver-" });
    const built = await new Deno.Command("/usr/bin/swiftc", { args: [source, "-o", binary] }).output();
    if (!built.success) throw new Error(new TextDecoder().decode(built.stderr).slice(0, 2000));
    return new WebKit(binary, args);
  }

  async #read() {
    let text = "";
    for await (const chunk of this.#process.stdout.pipeThrough(new TextDecoderStream())) {
      text += chunk;
      let end;
      while ((end = text.indexOf("\n")) >= 0) {
        const answer = JSON.parse(text.slice(0, end));
        text = text.slice(end + 1);
        const waiting = this.#waiting.get(answer.id);
        this.#waiting.delete(answer.id);
        if (answer.error) waiting?.reject(new Error(answer.error));
        else waiting?.resolve(answer.value ?? "null");
      }
    }
    for (const waiting of this.#waiting.values()) waiting.reject(new Error("the browser ended"));
  }

  ask(op: string, tab: number, value = ""): Promise<string> {
    const id = ++this.#last;
    return new Promise((resolve, reject) => {
      this.#waiting.set(id, { resolve, reject });
      this.#input.write(new TextEncoder().encode(JSON.stringify({ id, op, tab, value }) + "\n"));
    });
  }

  page(): Promise<WebKitPage> {
    return Promise.resolve(new WebKitPage(this, ++this.#tabs));
  }

  async close() {
    await this.#input.close().catch(() => {});
    this.#process.kill();
    await this.#process.status;
  }
}

export class WebKitPage {
  errors: string[] = [];

  constructor(private browser: WebKit, private tab: number) {}

  async goto(url: string) {
    await this.browser.ask("load", this.tab, url);
    await this.waitFor(`location.href !== "about:blank" && document.readyState === "complete"`, url, 60000);
  }

  // deno-lint-ignore no-explicit-any
  async eval(expression: string): Promise<any> {
    return JSON.parse(await this.browser.ask("eval", this.tab, expression));
  }

  async waitFor(expression: string, what: string, ms = 30000) {
    const until = Date.now() + ms;
    while (Date.now() < until) {
      try {
        if (await this.eval(`!!(${expression})`)) return;
      } catch { /* between two pages */ }
      await new Promise((r) => setTimeout(r, 100));
    }
    throw new Error(`timed out waiting for ${what}`);
  }

  /** A mouse press and release in the middle of the element, as events the page makes itself. */
  async click(selector: string) {
    await this.eval(`((e) => {
      const b = e.getBoundingClientRect();
      const o = { bubbles: true, cancelable: true, composed: true, clientX: b.x + b.width / 2, clientY: b.y + b.height / 2, button: 0, pointerId: 1, pointerType: "mouse", isPrimary: true };
      for (const [T, name, more] of [[PointerEvent, "pointerdown", { buttons: 1 }], [MouseEvent, "mousedown", { buttons: 1 }], [PointerEvent, "pointerup", {}], [MouseEvent, "mouseup", {}], [MouseEvent, "click", { detail: 1 }]])
        e.dispatchEvent(new T(name, { ...o, ...more }));
    })(document.querySelector(${JSON.stringify(selector)}))`);
  }

  /** A key down and up, to whatever has the focus. */
  async key(name: string) {
    await this.eval(`["keydown", "keyup"].forEach((type) => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent(type, { key: ${JSON.stringify(name)}, code: ${JSON.stringify(name)}, bubbles: true, cancelable: true })))`);
  }

  async send(method: string, params: { text?: string } = {}) {
    if (method === "Input.insertText") await this.eval(`document.execCommand("insertText", false, ${JSON.stringify(params.text)})`);
    else if (method === "Page.close") await this.browser.ask("close", this.tab);
  }

  async screenshot(path: string) {
    await this.browser.ask("shot", this.tab, path);
  }

  /** What the page has complained of since it was loaded. */
  async readErrors(): Promise<string[]> {
    return this.errors = await this.eval("window.__errors ?? []");
  }
}
