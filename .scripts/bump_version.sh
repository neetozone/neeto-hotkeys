set -e

# Runs on every push to main. When the merged PR has a size label, publishes
# the package to npm and opens a "Bump version" PR, because main only accepts
# changes through pull requests.

install_gh() {
  type -p curl >/dev/null || sudo apt install curl -y
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
  sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt update
  sudo apt install gh -y
}

# NeetoCI's own token pushes the branch, so this one only reads the repo and opens the PR.
mint_token() {
  : "${GH_REPO_FULL_NAME:?is not set, so the token cannot be limited to this repo}"
  GITHUB_APP_TOKEN_REPOSITORIES="${GH_REPO_FULL_NAME#*/}" \
    GITHUB_APP_TOKEN_PERMISSIONS="contents:read,pull_requests:write" \
    bash .scripts/mint_github_app_token.sh --print
}

bump_package() {
  echo "== Bump the NPM package version =="
  yarn install --frozen-lockfile
  yarn build
  yarn config set version-tag-prefix "v"
  yarn version --"$VERSION_LABEL" --no-git-tag-version
  : "${NPM_TOKEN:?is not set. Add it as a NeetoCI variable}"
  (
    export NEETOHQ_NPM_TOKEN="$NPM_TOKEN"
    bash "$(git rev-parse --show-toplevel)/.scripts/stage_and_approve.sh"
  )
}

raise_pr() {
  git config user.name "neeto-automation-bot[bot]"
  git config user.email "329654883+neeto-automation-bot[bot]@users.noreply.github.com"
  git config core.hooksPath /dev/null
  git push origin --delete bump-version || true
  git checkout -b bump-version
  git add package.json
  git commit -m "Bump version"
  git push --set-upstream origin bump-version
  gh pr create -B main -H bump-version -t "Bump version" -b "This is an automated PR." -l instant-mergepr
}

install_gh
# Requested once, before anything is published. It lasts an hour, as long as NeetoCI lets this job run.
GH_TOKEN="$(mint_token)"
export GH_TOKEN
# Dependency and build code runs after this and must not inherit the App's signing key.
unset GITHUB_BOT_PRIVATE_KEY

LATEST_COMMIT_SHA=$(git log -1 --pretty=format:"%H")
echo "Latest commit SHA: $LATEST_COMMIT_SHA"

PR_NUMBER=$(gh pr list --state merged --search "$LATEST_COMMIT_SHA" --json number --jq ".[0].number")
echo "Last merged PR number: $PR_NUMBER"

[[ -z "$PR_NUMBER" ]] && exit 0

PR_LABELS=$(gh pr view "$PR_NUMBER" --json labels --jq ".labels[].name" | tr "\n" " ")
echo "PR labels: $PR_LABELS"

VERSION_LABEL=""
for version_label in major minor patch; do
  if echo " $PR_LABELS " | grep -q " $version_label "; then
    VERSION_LABEL="$version_label"
    break
  fi
done
echo "Version label selected: ${VERSION_LABEL:-none}"

[[ -z "$VERSION_LABEL" ]] && exit 0

bump_package
raise_pr
