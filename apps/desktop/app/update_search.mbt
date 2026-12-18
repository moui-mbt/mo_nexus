///|
/// Search reducers, extracted from `update_full` (stage 1 of
/// `docs/refactor-desktop-reducer.md`). The signature matches the other feature
/// reducers (`bot_setup_update`) so the router only dispatches: the `_` arm keeps
/// the usual fallback when the feature sees a message it does not own.
fn update_search(
  model : Model,
  msg : Msg,
) -> (Model, Array[MachineCommand]) {
  let none : Array[MachineCommand] = []
  match msg {
    SearchQuery(value) =>
      ({ ..model, search: { ..model.search, query: value, }, }, none)
    SearchSubmit => {
      let query = model.search.query.trim().to_owned()
      if query == "" {
        (
          {
            ..model,
            search: {
              ..model.search,
              message: tr(
                model.lang,
                "type a query first",
                "请先输入查询内容",
              ),
            },
          },
          none,
        )
      } else {
        (
          {
            ..model,
            search: {
              ..model.search,
              message: tr(model.lang, "searching for ", "正在搜索 ") +
              query +
              "...",
            },
          },
          [SearchSessions(query)],
        )
      }
    }
    SearchLoaded(hits, backend) =>
      (
        {
          ..model,
          search: {
            ..model.search,
            hits,
            backend,
            message: "hits: " +
            hits.length().to_string() +
            (if backend == "" { "" } else { " · backend " + backend }),
          },
        },
        none,
      )
    _ => (model, none)
  }
}
