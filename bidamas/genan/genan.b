@moduledoc """
genan (原案) — the original draft: intent compiled into the one spec artifact
a factory reviews.

原案 is the first written form of a plan, the draft every later artifact
renders from. This package owns that draft's shape and its lowerings: a
spec is an intent, its invariants (each checked by a test, a proof or a
witness) and its acceptance criteria. `to_openapi` lowers a spec to the
OpenAPI 3.0 document `sekkei` deserializes, so forge-gen can render every
surface from the one draft; `contract_b3` hashes the acceptance contract
for the task ledger; `grammar_guard` is the check side of
grammar-constrained generation — generated text that is not a spec shape
is refused as data, never parsed hopefully.

    clean?(checked(spec("greet", [invariant("idem", "same input, same answer", :test)], []))) #=> true
"""

use("kyohi", %i[clean? refusal])
use("retsu", %i[first is_empty size])
use("shomei", [:hash_message])

@doc """
invariant: one property a spec promises, named, stated in words, and checked
one way: by a test, a proof or a witness.

    invariant("idem", "same input, same answer", :test).check_kind #=> :test
"""
record invariant(name, statement, check_kind)

@doc """
criterion: one acceptance criterion of a spec: an operation on a path that
answers with a status, and what that answer means.

    criterion("/hello", :get, 200, "the greeting").status #=> 200
"""
record criterion(path, operation, status, description)

@doc """
spec is the one draft a factory reviews, saying why the work exists, what
must stay true of it, and what it is held to on delivery.

    spec("greet", [], []).intent #=> "greet"
"""
record spec(intent, invariants, acceptance)

@doc """
draft: a spec with the refusals its check found, carried as data in the
kyohi shape; a draft with no refusals is clean.

    clean?(draft(spec("x", [], []), [])) #=> true
"""
record draft(spec, refusals)

@doc """
check_kinds: The closed set of ways an invariant is checked: a test that
must pass, a proof that must hold, or a witness that must be recorded. An
invariant checked any other way is refused.

    check_kinds == [:proof, :test, :witness] #=> true
"""
def check_kinds()
  %i[proof test witness]
end

@doc """
refusals_of: The refusals a spec's invariants carry: one per invariant
whose check kind is not one of test, proof or witness. A draft is checked
before it is rendered, so a wrong kind never reaches a compiler.

    size(refusals_of(spec("x", [invariant("idem", "stays put", :vibe)], []))) #=> 1
"""
def refusals_of(s)
  map(
    fn(i)
      refusal(
        :genan_check_kind,
        "invariant #{i.name} checked by #{to_s(i.check_kind)}, which is not one of test, proof, witness"
      )
    end,
    filter((i) -> not member?(i.check_kind, check_kinds), s.invariants)
  )
end

@doc """
checked: The draft from a spec, with every refusal carried as data in the
kyohi shape. The spec itself passes through untouched; a caller renders
only a draft that is ok.

    size(checked(spec("x", [invariant("idem", "stays put", :test)], [])).refusals) #=> 0
"""
def checked(s)
  draft(s, refusals_of(s))
end

@doc """
to_openapi: A spec lowered to the OpenAPI 3.0 document sekkei
deserializes: one path per acceptance criterion's path, one operation per
criterion, one response per status. The draft of record for forge-gen.

    to_openapi(spec("greet", [], [criterion("/hello", :get, 200, "the greeting")]))[:info][:title] #=> "greet"
"""
def to_openapi(s)
  {
    openapi: "3.0.3",
    info: {title: s.intent, version: "0.1.0"},
    paths: paths_of(s.acceptance)
  }
end

@doc """
paths_of: The paths object from acceptance criteria: each criterion adds
its operation under its path, with one response keyed by its status as
text, the shape OpenAPI itself uses. A second criterion on the same path
and operation widens the responses rather than replacing them.

    paths_of([criterion("/hello", :get, 200, "the greeting")])["/hello"][:get][:responses]["200"][:description] #=> "the greeting"
"""
def paths_of(criteria)
  reduce(
    fn(acc, c)
      ops = get(acc, c.path)
      ops = if ops.nil?
        {}
      else
        ops
      end
      op = get(ops, c.operation)
      responses = if op.nil?
        {}
      else
        op[:responses]
      end
      assoc(
        acc,
        c.path,
        assoc(
          ops,
          c.operation,
          {
            responses: assoc(
              responses,
              to_s(c.status),
              {description: c.description}
            )
          }
        )
      )
    end,
    {},
    criteria
  )
end

@doc """
contract_b3: The acceptance contract's hash: the criteria rendered in
blue's canonical literal form (keys sorted, equal criteria rendering
equally) and hashed with BLAKE3. The intent and the invariants do not
enter it — the contract is what the factory is held to, not why.

    contract_b3(spec("a", [], [criterion("/a", :get, 200, "d")])) == contract_b3(spec("b", [], [criterion("/a", :get, 200, "d")])) #=> true
"""
def contract_b3(s)
  hash_message(to_s(s.acceptance))
end

@doc """
grammar_guard: The refusals generated text carries when it is not a spec:
not JSON at all, or JSON without the three fields a spec holds. The
constraint side lives in the caller; this is the check the caller runs on
what came back.

    first(first(grammar_guard("not json"))) #=> :genan_not_json
"""
def grammar_guard(text)
  parsed = json_parse(text) rescue nil
  if parsed.nil?
    [
      refusal(
        :genan_not_json,
        "generated text is not a JSON object, so it is not a spec draft"
      )
    ]
  else
    missing = filter(
      (k) -> json_get(parsed, k).nil?,
      %w[intent invariants acceptance]
    )
    if is_empty(missing)
      []
    else
      [
        refusal(
          :genan_shape,
          "generated JSON has no #{join(missing, ", ")}; a spec draft holds all three"
        )
      ]
    end
  end
end

test "an empty spec checks clean and lowers to an empty paths object"
  s = spec("empty", [], [])
  assert clean?(checked(s)) == true
  assert to_openapi(s)[:paths] == {}
end

test "an invariant checked by an unknown kind refuses as data"
  bad = checked(spec("x", [invariant("idem", "stays put", :vibe)], []))
  assert size(bad.refusals) == 1
  assert first(first(bad.refusals)) == :genan_check_kind
  assert clean?(
    checked(spec("x", [invariant("idem", "stays put", :test)], []))
  ) == true
end

test "the identity: a criterion lowers to its path, operation and response"
  doc = to_openapi(
    spec("greet", [], [criterion("/hello", :get, 200, "the greeting")])
  )
  assert doc[:info][:title] == "greet"
  assert doc[:paths]["/hello"][:get][:responses]["200"][:description] ==
    "the greeting"
end

test "a second criterion on the same path widens the responses, never replaces"
  doc = to_openapi(
    spec(
      "greet",
      [],
      [
        criterion("/hello", :get, 200, "the greeting"),
        criterion("/hello", :get, 404, "no such greeter")
      ]
    )
  )
  responses = doc[:paths]["/hello"][:get][:responses]
  assert responses["200"][:description] == "the greeting"
  assert responses["404"][:description] == "no such greeter"
end

test "the contract hashes the acceptance, not the intent: two specs one acceptance apart"
  a = spec("a", [], [criterion("/a", :get, 200, "d")])
  b = spec("b", [], [criterion("/a", :get, 200, "d")])
  c = spec("a", [], [criterion("/a", :get, 200, "different")])
  assert contract_b3(a) == contract_b3(b)
  assert contract_b3(a) != contract_b3(c)
end

test "the grammar guard refuses what is not a spec and passes what is"
  good = json_stringify({intent: "x", invariants: [], acceptance: []})
  assert is_empty(grammar_guard(good)) == true
  assert size(grammar_guard("not json")) == 1
  assert first(first(grammar_guard("not json"))) == :genan_not_json
  assert first(first(grammar_guard(json_stringify({intent: "x"})))) ==
    :genan_shape
end

test "a control: the guard passes only because the shape holds; drop a field and it refuses"
  good = json_stringify({intent: "x", invariants: [], acceptance: []})
  stripped = json_stringify({intent: "x", acceptance: []})
  assert is_empty(grammar_guard(good)) == true
  assert is_empty(grammar_guard(stripped)) == false
end

test "a draft is clean only when it carries no refusals"
  s = spec("x", [], [])
  assert clean?(draft(s, [])) == true
  assert clean?(draft(s, [refusal(:genan_shape, "no intent")])) == false
  assert draft(s, []).spec == s
end

test "check_kinds is the closed set test, proof, witness"
  assert check_kinds == %i[proof test witness]
  assert member?(:vibe, check_kinds) == false
end

test "refusals_of names each invariant with a wrong kind, and none for an empty spec"
  assert refusals_of(spec("x", [], [])) == []
  rs = refusals_of(
    spec(
      "x",
      [
        invariant("a", "holds", :proof),
        invariant("b", "holds", :vibe),
        invariant("c", "holds", :hope)
      ],
      []
    )
  )
  assert size(rs) == 2
  assert map(kyohi::kind, rs) == %i[genan_check_kind genan_check_kind]
end

test "paths_of keeps operations on one path apart and is empty for no criteria"
  assert paths_of([]) == {}
  ps = paths_of(
    [
      criterion("/hello", :get, 200, "the greeting"),
      criterion("/hello", :post, 201, "a greeting made"),
      criterion("/bye", :get, 200, "farewell")
    ]
  )
  assert ps["/hello"][:get][:responses]["200"][:description] == "the greeting"
  assert ps["/hello"][:post][:responses]["201"][:description] ==
    "a greeting made"
  assert ps["/bye"][:get][:responses]["200"][:description] == "farewell"
end
