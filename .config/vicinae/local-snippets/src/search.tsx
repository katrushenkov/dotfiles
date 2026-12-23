import { Action, ActionPanel, Clipboard, List, PopToRootType, closeMainWindow } from "@vicinae/api";
import { readFileSync, realpathSync, renameSync, writeFileSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { useState } from "react";

type Selection = "paste" | "copy";

function readSnippets(session?: string) {
  try {
    if (session && (realpathSync(dirname(resolve(session))) !== realpathSync(tmpdir()) ||
        !/^vicinae-snippets\.[a-zA-Z0-9]+$/.test(basename(session)))) {
      throw new Error("Invalid snippet picker session");
    }
    const source = session
      ? readFileSync(join(session, "source"), "utf8")
      : join(homedir(), ".local/src/datagrip/snippets");
    const entries = readFileSync(source, "utf8").split(/\r?\n/).flatMap((line, index) => {
      if (!line || line.startsWith("#")) return [];
      const comment = line.indexOf(" #");
      const text = comment === -1 ? line : line.slice(0, comment);
      return text ? [{ id: String(index), line, text, search: line.toLowerCase() }] : [];
    });
    return { entries, error: "" };
  } catch (error) {
    return { entries: [], error: error instanceof Error ? error.message : String(error) };
  }
}

export default function Search({ arguments: { session } = {} }: { arguments?: { session?: string } }) {
  const [query, setQuery] = useState("");
  const [{ entries, error }] = useState(() => readSnippets(session));
  const needle = query.toLowerCase();

  async function select(action: Selection, text: string) {
    if (session) {
      const temporary = join(session, "result.tmp");
      writeFileSync(temporary, `${action}\n${text}`, { mode: 0o600, flag: "wx" });
      renameSync(temporary, join(session, "result"));
    } else {
      await Clipboard.copy(text);
    }
    await closeMainWindow({ popToRootType: PopToRootType.Immediate });
  }

  return (
    <List filtering={false} onSearchTextChange={setQuery} searchBarPlaceholder="Search snippets by substring">
      {entries.filter(({ search }) => search.includes(needle)).map(({ id, line, text }) => (
        <List.Item
          key={id}
          id={id}
          title={line}
          actions={
            <ActionPanel>
              {session && <Action title="Paste" onAction={() => select("paste", text)} />}
              <Action
                title="Copy"
                shortcut={{ modifiers: ["opt"], key: "return" }}
                onAction={() => select("copy", text)}
              />
            </ActionPanel>
          }
        />
      ))}
      <List.EmptyView title={error ? "Unable to load snippets" : "No matching snippets"} description={error || undefined} />
    </List>
  );
}
