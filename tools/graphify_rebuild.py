"""Rebuild the graphify knowledge graph (graphify-out/) with NO LLM calls.

Code (src/) is re-extracted with graphify's AST pass; the docs (docs/) come from the committed semantic cache
(graphify-out/cache/semantic, filled by a /graphify run in Claude Code). A doc that changed since its cache entry is
left out and listed: run `/graphify . --update` in Claude Code to re-read it (that costs tokens).
Community names come from graphify-out/.graphify_labels.json when the clusters still match.

usage (repo root, graphify's own python):  "$(uv tool dir)/graphifyy/bin/python" tools/graphify_rebuild.py
The cloud environment's setup script runs this at the start of every session. Scope: .graphifyignore.
"""
import json
import sys
from pathlib import Path

from graphify.analyze import god_nodes, suggest_questions, surprising_connections
from graphify.build import build_from_json
from graphify.cache import check_semantic_cache
from graphify.cluster import cluster, score_all
from graphify.detect import detect, save_manifest
from graphify.export import to_json
from graphify.extract import collect_files, extract
from graphify.report import generate

ROOT = Path.cwd()
OUT = ROOT / "graphify-out"
SPEC = ROOT / ".claude/skills/graphify/references/extraction-spec.md"


def main():
    OUT.mkdir(exist_ok=True)
    (OUT / ".graphify_python").write_text(sys.executable, encoding="utf-8")
    (OUT / ".graphify_root").write_text(str(ROOT), encoding="utf-8")
    det = detect(ROOT)
    files = det["files"]

    code = []
    for f in files.get("code", []):
        p = Path(f)
        code.extend(collect_files(p) if p.is_dir() else [p])
    code = [p for p in code if p.suffix in (".lua", ".luau", ".py", ".js", ".ts")]
    ast = extract(code, cache_root=ROOT, root=ROOT) if code else {"nodes": [], "edges": []}

    docs = [f for cat in ("document", "paper", "image") for f in files.get(cat, [])]
    nodes, edges, hyper, missing = check_semantic_cache(docs, root=str(ROOT), prompt_file=str(SPEC))
    for n in nodes:
        n.setdefault("_origin", "semantic")
    for e in edges:
        e.setdefault("_origin", "semantic")

    seen = {n["id"] for n in ast["nodes"]}
    merged_nodes = list(ast["nodes"])
    for n in nodes:
        if n["id"] not in seen:
            seen.add(n["id"])
            merged_nodes.append(n)
    extraction = {"nodes": merged_nodes, "edges": ast["edges"] + edges, "hyperedges": hyper,
                  "input_tokens": 0, "output_tokens": 0}

    G = build_from_json(extraction, root=str(ROOT), directed=False)
    if G.number_of_nodes() == 0:
        print("graphify_rebuild: empty graph, nothing written")
        return 1
    communities = cluster(G)
    cohesion = score_all(G, communities)
    labels = {cid: "Community " + str(cid) for cid in communities}
    lf = OUT / ".graphify_labels.json"
    if lf.exists():
        saved = {int(k): v for k, v in json.loads(lf.read_text(encoding="utf-8")).items()}
        if set(saved) == set(communities):
            labels = saved
        else:
            print("graphify_rebuild: clusters changed, community names reset (run /graphify to name them again)")
    gods = god_nodes(G)
    surprises = surprising_connections(G, communities)
    questions = suggest_questions(G, communities, labels)
    to_json(G, communities, str(OUT / "graph.json"), force=True, community_labels=labels)
    report = generate(G, communities, cohesion, labels, gods, surprises, det, {"input": 0, "output": 0}, str(ROOT),
                      suggested_questions=questions)
    (OUT / "GRAPH_REPORT.md").write_text(report, encoding="utf-8")

    from graphify.cli import _stamped_manifest_files
    corpus = det.get("all_files") or files
    stamped = _stamped_manifest_files(corpus, extraction, ROOT, partial_source_files=set(missing))
    save_manifest(stamped, root=str(ROOT), scan_corpus={f for fl in corpus.values() for f in fl},
                  clear_semantic=set(missing) or None)
    print(f"graphify_rebuild: {G.number_of_nodes()} nodes, {G.number_of_edges()} edges, {len(communities)} communities, "
          f"{len(docs) - len(missing)}/{len(docs)} docs from cache")
    for m in missing:
        print("  doc not in cache (changed?):", m)
    return 0


if __name__ == "__main__":
    sys.exit(main())
