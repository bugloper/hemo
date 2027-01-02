"""Uses a generated app only through its openapi.json: check-api.py openapi.json http://127.0.0.1:PORT

Every answer must look as the description says. Then it checks the limit on `GET /`, which
check-generated-app.sh sets to 20 a minute, under load, and what other sites may do.
"""
import json, sys, time, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

description, base = json.load(open(sys.argv[1])), sys.argv[2]
operations = {o["operationId"]: (method, path, o) for path, item in description["paths"].items() for method, o in item.items()}


def resolve(schema):
    return description["components"]["schemas"][schema["$ref"].split("/")[-1]] if "$ref" in schema else schema


def check(value, schema, where):
    schema = resolve(schema)
    if "anyOf" in schema:
        for option in schema["anyOf"]:
            try: return check(value, option, where)
            except AssertionError: pass
        raise AssertionError(f"{where}: {value!r} fits nothing in {schema}")
    kind = schema.get("type")
    kinds = {"object": dict, "array": list, "string": str, "boolean": bool, "integer": int, "number": (int, float), "null": type(None)}
    assert kind is None or (isinstance(value, kinds[kind]) and (kind == "boolean" or not isinstance(value, bool))), f"{where}: {value!r} isn't {kind}"
    if kind == "object":
        for name in schema.get("required", []): assert name in value, f"{where}: {name} is missing"
        for name, v in value.items():
            assert name in schema["properties"], f"{where}: {name} isn't described"
            check(v, schema["properties"][name], f"{where}.{name}")
    if kind == "array":
        for v in value: check(v, schema["items"], f"{where}[]")


def send(method, path, body=None, headers={}):
    request = urllib.request.Request(base + path, method=method.upper(), data=body, headers=headers)
    try: answer = urllib.request.urlopen(request)
    except urllib.error.HTTPError as e: answer = e
    return answer.status, answer.headers, answer.read()


def call(name, body=None, headers={}, **params):
    """Calls an operation as the description says, and checks its answer."""
    method, path, operation = operations[name]
    query = {}
    for p in operation["parameters"]:
        if p["name"] not in params:
            assert not p["required"], f"{name} needs {p['name']}"
        elif p["in"] == "path": path = path.replace("{%s}" % p["name"], str(params[p["name"]]))
        else: query[p["name"]] = params[p["name"]]
    if query: path += "?" + urllib.parse.urlencode(query)
    if body is not None:
        assert "application/json" in operation["requestBody"]["content"], name
        headers = {"Content-Type": "application/json", **headers}
    status, got, text = send(method, path, None if body is None else json.dumps(body).encode(), headers)
    answers = operation["responses"]
    described = answers.get(str(status)) or answers.get(f"{status // 100}XX") or answers["default"]
    assert status < 400 or described is answers["default"], f"{name}: {status}"
    assert status >= 400 or described is not answers["default"], f"{name}: {status} isn't described"
    content = described.get("content")
    if content:
        media = got["Content-Type"].split(";")[0]
        value = json.loads(text) if "json" in media else text.decode()
        check(value, content[media]["schema"], name)
        return status, value, got
    assert answers.get("2XX") is described or not text, f"{name}: a body isn't described"
    return status, None, got


_, post, _ = call("posts_create", {"title": "One"})
assert post["body"] is None
assert call("posts_show", id=post["id"])[1] == post
assert call("posts_update", {"title": "Two", "body": "text"}, id=post["id"])[1]["body"] == "text"
assert call("posts_index", page=1)[1]["total"] >= 1
assert [e["field"] for e in call("posts_create", {"title": ""})[1]["errors"]] == ["title"]
assert call("posts_delete", id=post["id"])[0] == 204
assert call("posts_show", id=post["id"])[0] == 404
status, _, headers = call("account_sign_up", {"email": "api@example.com", "password": "a long password"})
assert status < 300 and call("account_show", headers={"Cookie": headers["Set-Cookie"].split(";")[0]})[1]["email"] == "api@example.com"
assert call("account_show")[0] == 401

# 300 requests at once from each of two addresses. A new one is allowed every 3 seconds.
began = time.time()
with ThreadPoolExecutor(50) as pool:
    results = list(pool.map(lambda i: (i % 2, send("get", "/", headers={"X-Forwarded-For": f"203.0.113.{i % 2}"})), range(600)))
most = 20 + int((time.time() - began) / 3) + 1
for address in (0, 1):
    passed = sum(1 for a, r in results if a == address and r[0] == 200)
    assert 20 <= passed <= most, f"the limit of 20 let {passed} through"
assert all(r[0] == 200 or (r[0] == 429 and int(r[1]["Retry-After"]) > 0) for _, r in results)

friend = {"Origin": "https://friend.example", "Sec-Fetch-Site": "cross-site", "Content-Type": "application/json"}
status, headers, _ = send("options", "/posts", headers={**friend, "Access-Control-Request-Method": "POST"})
assert status == 204 and headers["Access-Control-Allow-Origin"] == "https://friend.example", (status, str(headers))
new = json.dumps({"title": "From a friend"}).encode()
assert send("post", "/posts", new, friend)[0] == 201
assert send("post", "/posts", new, {**friend, "Origin": "https://stranger.example"})[0] == 403
assert send("post", "/posts", new, {**friend, "Cookie": "a=b"})[0] == 403
print(f"api: ok, {len(operations)} operations described")
