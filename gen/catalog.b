use("mokuroku", %i[catalog_of registered_only render_markdown])

def main()
  manifest = json_get(json_parse(read_file("Bluefile.lock")), :manifest)
  catalog = json_get(manifest, :catalog)
  ledger = path_join(path_dirname(catalog), "NAMES.md")
  records = catalog_of(json_get(manifest, :packages))
  if path_exists(ledger)
    records = registered_only(read_file(ledger), records)
  end
  write_file(catalog, render_markdown(records))
  write_stdout(catalog)
end
