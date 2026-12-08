# ── Git aliases (ported from oh-my-zsh git plugin) ────────────────────────────

# Helper: current branch name
git_current_branch() {
  git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null
}

# Helper: main branch (tries main, then master, then trunk)
git_main_branch() {
  local b
  for b in main master trunk; do
    git show-ref -q --verify "refs/heads/$b" 2>/dev/null && echo "$b" && return
  done
  echo "main"
}

# ── Core ──────────────────────────────────────────────────────────────────────
alias g='git'
alias gst='git status'
alias gss='git status -s'
alias gsb='git status -sb'
alias gsh='git show'
alias gcount='git shortlog -sn'
alias gbl='git blame -b -w'
alias grt='cd "$(git rev-parse --show-toplevel || echo .)"'

# ── Add ───────────────────────────────────────────────────────────────────────
alias ga='git add'
alias gaa='git add --all'
alias gapa='git add --patch'
alias gau='git add --update'

# ── Branch ────────────────────────────────────────────────────────────────────
alias gb='git branch'
alias gba='git branch -a'
alias gbd='git branch -d'
alias gbD='git branch -D'
alias gbr='git branch --remote'
alias gbnm='git branch --no-merged'

# ── Commit ────────────────────────────────────────────────────────────────────
alias gc='git commit -v'
alias gcmsg='git commit -m'
alias gcam='git commit -a -m'
alias gca='git commit -v -a'
alias gcn='git commit -v --no-edit --amend'
alias gcs='git commit -S'

# ── Checkout / Switch ─────────────────────────────────────────────────────────
alias gco='git checkout'
alias gcb='git checkout -b'
alias gcm='git checkout $(git_main_branch)'
alias gcd='git checkout develop'
alias gsw='git switch'
alias gswc='git switch -c'
alias gswm='git switch $(git_main_branch)'

# ── Cherry-pick ───────────────────────────────────────────────────────────────
alias gcp='git cherry-pick'
alias gcpa='git cherry-pick --abort'
alias gcpc='git cherry-pick --continue'

# ── Clone ─────────────────────────────────────────────────────────────────────
alias gcl='git clone --recurse-submodules'
alias gclean='git clean -id'

# ── Diff ──────────────────────────────────────────────────────────────────────
alias gd='git diff'
alias gds='git diff --staged'
alias gdca='git diff --cached'
alias gdw='git diff --word-diff'

# ── Fetch ─────────────────────────────────────────────────────────────────────
alias gf='git fetch'
alias gfa='git fetch --all --prune'
alias gfo='git fetch origin'

# ── Log ───────────────────────────────────────────────────────────────────────
alias glo='git log --oneline --decorate'
alias glg='git log --stat'
alias glog='git log --oneline --decorate --graph'
alias gloga='git log --oneline --decorate --graph --all'
alias glol="git log --graph --pretty='%Cred%h%Creset -%C(auto)%d%Creset %s %Cgreen(%ar) %C(bold blue)<%an>%Creset'"
alias glola="git log --graph --pretty='%Cred%h%Creset -%C(auto)%d%Creset %s %Cgreen(%ar) %C(bold blue)<%an>%Creset' --all"

# ── Merge ─────────────────────────────────────────────────────────────────────
alias gm='git merge'
alias gma='git merge --abort'
alias gmc='git merge --continue'
alias gmom='git merge origin/$(git_main_branch)'

# ── Pull / Push ───────────────────────────────────────────────────────────────
alias gl='git pull'
alias gup='git pull --rebase'
alias gupa='git pull --rebase --autostash'
alias ggpull='git pull origin "$(git_current_branch)"'
alias gp='git push'
alias gpf='git push --force-with-lease'
alias gpsup='git push --set-upstream origin "$(git_current_branch)"'
alias ggpush='git push origin "$(git_current_branch)"'

# ── Rebase ────────────────────────────────────────────────────────────────────
alias grb='git rebase'
alias grba='git rebase --abort'
alias grbc='git rebase --continue'
alias grbi='git rebase -i'
alias grbs='git rebase --skip'
alias grbm='git rebase $(git_main_branch)'

# ── Remote ────────────────────────────────────────────────────────────────────
alias gr='git remote'
alias gra='git remote add'
alias grv='git remote -v'
alias grmv='git remote rename'
alias grrm='git remote remove'
alias grset='git remote set-url'

# ── Reset ─────────────────────────────────────────────────────────────────────
alias grh='git reset'
alias grhh='git reset --hard'
alias gru='git reset --'

# ── Restore ───────────────────────────────────────────────────────────────────
alias grs='git restore'
alias grss='git restore --staged'

# ── Revert ────────────────────────────────────────────────────────────────────
alias grev='git revert'

# ── Stash ─────────────────────────────────────────────────────────────────────
alias gsta='git stash push'
alias gstaa='git stash apply'
alias gstc='git stash clear'
alias gstd='git stash drop'
alias gstl='git stash list'
alias gstp='git stash pop'
alias gsts='git stash show --text'
alias gstu='git stash push --include-untracked'
alias gstall='git stash push --all'

# ── Tags ──────────────────────────────────────────────────────────────────────
alias gts='git tag -s'
alias gtv='git tag | sort -V'

# ── Ignore ────────────────────────────────────────────────────────────────────
alias gignore='git update-index --assume-unchanged'
alias gunignore='git update-index --no-assume-unchanged'
alias gignored='git ls-files -v | grep "^[[:lower:]]"'
