"""Read a species data file. Legacy CFG assignments are parsed as data."""
import ast
import json
from pathlib import Path


class DictKeywords(ast.NodeTransformer):
    def visit_Call(self,node):
        if (not isinstance(node.func,ast.Name) or node.func.id != "dict" or
                node.args or any(keyword.arg is None for keyword in node.keywords)):
            raise ValueError("Use data values or dict(key=value, ...) in species files")
        return ast.Dict(keys=[ast.Constant(k.arg) for k in node.keywords],
                        values=[self.visit(k.value) for k in node.keywords])


def load_species(path):
    p = Path(path)
    if p.stat().st_size > 1024*1024:
        raise ValueError("Species configuration is too large")
    source = p.read_text(encoding="utf-8-sig")
    if p.suffix.lower() == ".json":
        data = json.loads(source)
    else:
        body = ast.parse(source).body
        if (len(body)!=1 or not isinstance(body[0],ast.Assign) or len(body[0].targets)!=1
                or not isinstance(body[0].targets[0],ast.Name) or body[0].targets[0].id!="CFG"):
            raise ValueError("Legacy files require one CFG = {...} assignment")
        data = ast.literal_eval(DictKeywords().visit(body[0].value))
    if not isinstance(data,dict) or not all(isinstance(k,str) and isinstance(v,dict) for k,v in data.items()):
        raise ValueError("Supply an object mapping species names to settings")
    return data
