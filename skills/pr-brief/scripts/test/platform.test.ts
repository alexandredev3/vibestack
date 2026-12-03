import assert from "node:assert/strict";
import { test } from "node:test";
import { authorName, fields, get, openNumbers, parseConcatenated, parseMrUrl, remoteKey, summarize, threads, UnreadableThreads } from "../platform.ts";

test("remote URLs reduce to host/repo, lowercased, without ports or credentials", () => {
  assert.equal(remoteKey("git@github.com:Acme/App.git"), "github.com/acme/app");
  assert.equal(remoteKey("ssh://git@gitlab.acme.io:2222/Team/Sub/App.git"), "gitlab.acme.io/team/sub/app");
  assert.equal(remoteKey("https://ana:tok3n@gitlab.com/team/app.git"), "gitlab.com/team/app");
  assert.equal(remoteKey("https://gitlab.acme.io:8443/team/app/"), "gitlab.acme.io/team/app");
  assert.equal(remoteKey("file:///tmp/app.git"), "");
  assert.equal(remoteKey("/tmp/app.git"), "");
});

test("PR and MR URLs parse on both platforms", () => {
  assert.deepEqual(parseMrUrl("https://github.com/Acme/App/pull/56/files"), {
    host: "github.com",
    repo: "acme/app",
    number: "56",
    kind: "pr",
    platform: "github",
  });
  assert.deepEqual(parseMrUrl("https://gitlab.com/Team/Sub/App/-/merge_requests/4021#note_3"), {
    host: "gitlab.com",
    repo: "team/sub/app",
    number: "4021",
    kind: "mr",
    platform: "gitlab",
  });
  assert.equal(parseMrUrl("https://gitlab.acme.io:8443/team/app/merge_requests/3")?.host, "gitlab.acme.io");
  assert.equal(parseMrUrl("https://github.com/acme/app/issues/5"), null);
});

test("GitLab and GitHub MR JSON normalize to the same fields", () => {
  const gl = fields("gitlab", {
    iid: 7,
    state: "opened",
    draft: true,
    sha: "h",
    diff_refs: { base_sha: "b", head_sha: "h2" },
    target_branch: "main",
    source_branch: "feat",
    web_url: "u",
    title: "multi\nline",
    source_project_id: 2,
    target_project_id: 1,
  });
  assert.equal(gl.number, "7");
  assert.equal(gl.state, "open");
  assert.equal(gl.draft, "yes");
  assert.equal(gl.head_sha, "h2");
  assert.equal(gl.base_sha, "b");
  assert.equal(gl.title, "multi line");
  assert.equal(gl.cross_repo, "yes");
  const gh = fields("github", { number: 56, state: "MERGED", isDraft: false, headRefOid: "h", baseRefName: "main", url: "u", title: "t", isCrossRepository: false });
  assert.equal(gh.state, "merged");
  assert.equal(gh.base_sha, "");
  assert.equal(fields("github", { baseRefOid: "tip" }).base_ref_sha, "tip");
  assert.equal(gh.cross_repo, "no");
});

test("GitLab threads skip system notes and track resolution", () => {
  const raw = [
    [
      { id: "d1", notes: [{ id: 11, system: false, resolvable: true, resolved: false, author: { username: "review-bot" }, body: "Missing index\n\ndetails", position: { new_path: "a.ts", new_line: 3 } }] },
      { id: "d2", notes: [{ id: 12, system: true, body: "added 1 commit" }] },
    ],
    [{ id: "d3", notes: [{ id: 13, resolvable: true, resolved: true, author: { username: "ana" }, body: "ok" }] }],
  ];
  const { list: t, truncated } = threads("gitlab", raw, "https://gitlab.com/team/app/-/merge_requests/7");
  assert.equal(truncated, false);
  assert.equal(t.length, 2);
  assert.deepEqual(
    { id: t[0].id, author: t[0].author, resolved: t[0].resolved, summary: t[0].summary, url: t[0].url, path: t[0].path, line: t[0].line },
    { id: "d1", author: "review-bot", resolved: false, summary: "Missing index", url: "https://gitlab.com/team/app/-/merge_requests/7#note_11", path: "a.ts", line: 3 },
  );
  assert.equal(t[1].resolved, true);
});

test("GitHub threads include review threads and plain comments", () => {
  const raw = {
    data: {
      repository: {
        pullRequest: {
          reviewThreads: { nodes: [{ id: "t1", isResolved: false, path: "x.ts", line: 9, comments: { nodes: [{ author: { login: "bot" }, body: "Bug", url: "u" }] } }] },
          comments: { nodes: [{ id: "c1", author: { login: "ana" }, body: "LGTM", url: "u2" }] },
          reviews: { nodes: [{ id: "r1", author: { login: "bo" }, body: "", url: "u3" }] },
        },
      },
    },
  };
  const { list: t, truncated } = threads("github", raw, "");
  assert.equal(truncated, false);
  assert.deepEqual(t.map((x) => [x.id, x.resolvable, x.resolved]), [["t1", true, false], ["c1", false, false]]);
});

test("paginated output splits into pages, and open numbers read from either platform", () => {
  assert.deepEqual(parseConcatenated('[{"iid":1}]\n[{"iid":2},{"iid":"3"}]'), [[{ iid: 1 }], [{ iid: 2 }, { iid: "3" }]]);
  assert.deepEqual(parseConcatenated('{"a":"} ]"}'), [{ a: "} ]" }]);
  assert.deepEqual(openNumbers("gitlab", [{ iid: 1 }, { iid: 2 }]), ["1", "2"]);
  assert.deepEqual(openNumbers("github", [{ number: 56 }]), ["56"]);
  assert.equal(get({ a: { b: [{ c: 5 }] } }, "a.b.0.c"), "5");
  assert.equal(get({ a: 1 }, "x.y"), "");
});

test("thread summaries drop markdown, and masked or bot authors read plainly", () => {
  assert.equal(
    summarize("- **Path:** `a.ts`\n- **Note:** check this\n\nsecond paragraph"),
    "Path: `a.ts` · Note: check this",
  );
  assert.equal(summarize("## Review summary\n\nbody"), "Review summary");
  assert.equal(authorName("****", "project_123_bot_abc456"), "project bot");
  assert.equal(authorName("Ana Lima", "ana.lima"), "Ana Lima");
  assert.equal(authorName("", "ana"), "ana");
});

test("an error response is unreadable, not zero threads, and extra pages are flagged", () => {
  assert.throws(() => threads("github", { data: { repository: null }, errors: [{ message: "x" }] }, ""), UnreadableThreads);
  assert.throws(() => threads("gitlab", [{ message: "401 Unauthorized" }], ""), UnreadableThreads);
  const more = {
    data: {
      repository: {
        pullRequest: {
          reviewThreads: { pageInfo: { hasNextPage: true }, nodes: [] },
          comments: { pageInfo: { hasNextPage: false }, nodes: [] },
          reviews: { nodes: [] },
        },
      },
    },
  };
  assert.equal(threads("github", more, "").truncated, true);
});
