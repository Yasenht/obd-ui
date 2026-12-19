/** Pictures and light files come from the app, on request: this page cannot
 * open any connection itself. */
export class Files {
  constructor(ask) {
    this.ask = ask;
    this.entries = new Map();
  }

  /** The bytes of [name], or null when the app has no such file. */
  get(name) {
    let entry = this.entries.get(name);
    if (!entry) {
      entry = { parts: [] };
      entry.ready = new Promise((resolve) => { entry.resolve = resolve; });
      this.entries.set(name, entry);
      this.ask(name);
    }
    return entry.ready;
  }

  chunk(name, data) {
    this.entries.get(name)?.parts.push(Uint8Array.from(atob(data), (c) => c.charCodeAt(0)));
  }

  end(name, found) {
    const entry = this.entries.get(name);
    if (!entry) return;
    if (!found) this.entries.delete(name);
    entry.resolve(found ? new Blob(entry.parts) : null);
    entry.parts = null;
  }
}
