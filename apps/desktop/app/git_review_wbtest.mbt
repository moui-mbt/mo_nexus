///|
test "Git review labels localize the non-git and empty-diff sentinels" {
  assert_eq(git_status_label_in("not a git repository", Chinese), "不是 Git 仓库")
  assert_eq(
    git_status_label_in("not a git repository", English),
    "not a git repository",
  )
  assert_eq(git_status_label_in("branch main\nclean", Chinese), "branch main\nclean")
  assert_eq(git_diff_label_in("(no diff)", Chinese), "（无差异）")
  assert_eq(git_diff_label_in("(no diff)", English), "(no diff)")
  assert_eq(git_diff_label_in("+changed", Chinese), "+changed")
}

///|
test "a Git review failure only updates the scope that failed" {
  let model = {
    ..Model::new(),
    chat_git_review_workspace: "ws_1",
    chat_git_review_worktree: "",
    chat_git_status_text: "branch main\nclean",
    chat_git_diff_text: "",
    chat_git_status_loading: false,
    chat_git_diff_loading: true,
  }
  let (after_diff, _diff_commands) = update_full(
    model,
    ChatGitReviewFailed("ws_1", "", "diff", "diff: git diff failed"),
  )
  assert_eq(after_diff.chat_git_status_text, "branch main\nclean")
  assert_eq(after_diff.chat_git_diff_text, "diff: git diff failed")
  assert_false(after_diff.chat_git_diff_loading)
  assert_false(after_diff.chat_git_status_loading)

  let (after_status, _status_commands) = update_full(
    after_diff,
    ChatGitReviewFailed("ws_1", "", "status", "git status: boom"),
  )
  assert_eq(after_status.chat_git_status_text, "git status: boom")
  assert_eq(after_status.chat_git_diff_text, "diff: git diff failed")
  assert_false(after_status.chat_git_status_loading)
}
