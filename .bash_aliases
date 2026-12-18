# ── gitsprs: sparse-clone only the folders/files you pick from a repo ──────────
# usage: gitsprs <repo-url | user/repo> [path ...] [options]      (gitsprs -h)
# needs: git >= 2.25 (sparse-checkout), bash >= 4
# how:   blobless clone (no file contents) -> sparse-checkout the picked paths
#        -> only those blobs are downloaded. Same idea as the Medium article,
#        wrapped in one command.

_gitsprs_help() {
  cat <<'EOF'
usage: gitsprs <repo-url | user/repo> [path ...] [options]

  no path    show the repo's top level and ask what to pull
  path       folder or file inside the repo  ("." = whole repo, needs a filter)

  -b, --branch BR    branch or tag                    (default: repo's default branch)
  -C, --dir DIR      clone into this directory, no cd needed   (default: current dir)
  -o, --out NAME     name of the new folder           (default: repo name; relative to -C)
  -d, --depth N      history depth, 0 = full          (default: 1)
  -t, --type EXT     keep only these file types       (-t md,py  or repeat -t)
  -x, --exclude EXT  drop these file types
  -n, --no-hidden    skip dotfiles / dot-folders inside the picked folders
  -G, --no-git       delete .git afterwards (plain files, no longer a repo)
      --no-gitfiles  also drop .gitignore .gitattributes .gitmodules .github (implies -G)
  -f, --flat         put the picked folder's contents directly in the new folder:
                     NAME/<content> instead of NAME/src/auth/<content>  (implies -G)

examples:
  gitsprs user/repo src/auth                 # one folder
  gitsprs user/repo src/auth README.md       # folder + a file
  gitsprs user/repo docs -t md -n -G         # only .md, no hidden stuff, no .git
  gitsprs user/repo . -t py -x pyc           # every .py in the repo
  gitsprs user/repo src/auth -C ~/work       # lands in ~/work/repo, you stay where you are
  gitsprs user/repo src/auth -C ~/work -o auth-only   # lands in ~/work/auth-only/src/auth/...
  gitsprs user/repo src/auth -C ~/work -o auth-only -f   # lands in ~/work/auth-only/<content>
  gitsprs https://github.com/user/repo/tree/main/src/auth    # paste a browser link
EOF
}

# does the real work; reads gitsprs' local vars (dest, paths, types, ...) via bash dynamic scope
_gitsprs_pick() {
  local p kind f rel base ext filtered=0
  local -a pats=() spec=()
  { [ -n "$types$xtypes" ] || [ "$nohidden" = 1 ]; } && filtered=1

  if [ ${#paths[@]} -eq 0 ]; then                                # no path given -> ask
    echo "top level of $name:"
    git -C "$dest" ls-tree HEAD | while IFS=$' \t' read -r _ kind _ f; do
      [ "$kind" = tree ] && f+=/
      echo "  $f"
    done
    read -e -r -p "pick paths (space separated, . = whole repo): " -a paths
    [ ${#paths[@]} -gt 0 ] || { echo "nothing picked" >&2; return 1; }
  fi

  for p in "${paths[@]}"; do
    p="${p#./}"; p="${p#/}"; p="${p%/}"; [ "$p" = . ] && p=""
    kind=$(git -C "$dest" cat-file -t "HEAD:$p" 2>/dev/null) || { echo "not in repo: ${p:-.}" >&2; return 1; }

    if [ "$kind" = blob ]; then pats+=("/$p"); continue; fi      # named file: always kept
    if [ "$filtered" = 0 ]; then                                 # plain folder: one pattern
      [ -n "$p" ] || { echo "'.' needs a filter (-t / -x / -n), otherwise just git clone" >&2; return 1; }
      pats+=("/$p/"); continue
    fi

    spec=(); [ -n "$p" ] && spec=(-- "$p")                       # filtered folder: list files, then keep matches
    while IFS= read -r -d '' f; do
      rel="${f#"$p"/}"
      [ "$nohidden" = 1 ] && [[ "/$rel" == */.* ]] && continue   # any dot-component below the picked folder
      base="${f##*/}"; ext=""; [[ "$base" == *.* ]] && ext="${base##*.}"; ext="${ext,,}"
      [ -n "$types" ]  && [[ "$types,"  != *",$ext,"* ]] && continue
      [ -n "$xtypes" ] && [[ "$xtypes," == *",$ext,"* ]] && continue
      pats+=("/$f")
    done < <(git -C "$dest" ls-tree -r -z --name-only HEAD "${spec[@]}")
  done

  [ ${#pats[@]} -gt 0 ] || { echo "no files matched your filters" >&2; return 1; }

  # escape glob chars so odd filenames match literally, then hand over as sparse patterns
  printf '%s\n' "${pats[@]}" | sed 's/[][*?\\]/\\&/g' \
    | git -C "$dest" sparse-checkout set --no-cone --stdin || return 1
  git -C "$dest" checkout -q 2>/dev/null; git -C "$dest" read-tree -mu HEAD   # fill the working tree
}

# --flat: lift what was picked out of its repo path (src/auth/x -> x) and drop .git.
# Built in a temp folder next to $dest, because a picked folder can hold a child named like
# its own parent (src/auth/src/...), which would clash if moved straight up in place.
_gitsprs_flatten() {
  local tmp p src e n
  local -a ents=()
  [ -n "$dest" ] || return 1
  tmp=$(mktemp -d "${dest%/}.flat.XXXXXX") || return 1

  for p in "${paths[@]}"; do
    p="${p#./}"; p="${p#/}"; p="${p%/}"; [ "$p" = . ] && p=""
    src="$dest${p:+/$p}"
    ents=()
    if [ -d "$src" ]; then                                       # folder: take everything directly inside it
      while IFS= read -r -d '' e; do ents+=("$e"); done < <(find "$src" -mindepth 1 -maxdepth 1 -print0)
    else                                                         # file: it becomes a top-level file
      ents=("$src")
    fi
    for e in "${ents[@]}"; do
      n="${e##*/}"; [ "$n" = .git ] && continue
      if [ -e "$tmp/$n" ]; then
        echo "--flat: '$n' comes from more than one picked path; pick fewer paths or drop -f" >&2
        rm -rf -- "$tmp"; return 1
      fi
      mv -- "$e" "$tmp/"
    done
  done
  rm -rf -- "$dest" && mv -- "$tmp" "$dest"
}

gitsprs() {
  local url="" parent="" out="" branch="" depth=1 types="" xtypes="" nohidden=0 nogit=0 nogitfiles=0 flat=0
  local -a paths=() copt=()
  local dest name v re gv count size

  while [ $# -gt 0 ]; do
    case "$1" in -b|--branch|-C|--dir|-o|--out|-d|--depth|-t|--type|-x|--exclude)
      [ -n "$2" ] || { echo "missing value for $1" >&2; return 1; } ;;
    esac
    case "$1" in
      -h|--help)       _gitsprs_help; return 0 ;;
      -b|--branch)     branch="$2"; shift 2 ;;
      -C|--dir)        parent="$2"; shift 2 ;;
      -o|--out)        out="$2"; shift 2 ;;
      -d|--depth)      depth="$2"; shift 2 ;;
      -t|--type)       v="${2//[. ]/}"; types+=",${v,,}"; shift 2 ;;       # md,py or .md
      -x|--exclude)    v="${2//[. ]/}"; xtypes+=",${v,,}"; shift 2 ;;
      -n|--no-hidden)  nohidden=1; shift ;;
      -G|--no-git)     nogit=1; shift ;;
      --no-gitfiles)   nogit=1; nogitfiles=1; shift ;;
      -f|--flat)       flat=1; nogit=1; shift ;;
      -*)              echo "unknown option: $1 (try gitsprs -h)" >&2; return 1 ;;
      *)               if [ -z "$url" ]; then url="$1"; else paths+=("$1"); fi; shift ;;
    esac
  done
  [ -n "$url" ] || { _gitsprs_help; return 1; }

  gv=$(git version | awk '{print $3}')
  [ "$(printf '%s\n2.25\n' "$gv" | sort -V | head -1)" = 2.25 ] || { echo "git >= 2.25 needed (have $gv)" >&2; return 1; }

  # a link copied from the browser: .../tree/<branch>/<folder>  (single-segment branch names only)
  re='^(https://github\.com/[^/]+/[^/]+)/(tree|blob)/([^/]+)(/(.+))?$'
  if [[ $url =~ $re ]]; then
    url="${BASH_REMATCH[1]}"; : "${branch:=${BASH_REMATCH[3]}}"
    [ -n "${BASH_REMATCH[5]}" ] && paths+=("${BASH_REMATCH[5]}")
  fi
  re='^[A-Za-z0-9_-][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$'            # user/repo shorthand
  [[ $url =~ $re ]] && url="https://github.com/$url"

  name="${url%/}"; name="${name%.git}"; name="${name##*[/:]}"
  dest="${out:-$name}"
  if [ -n "$parent" ]; then                                      # -C: clone from "over there", like git -C
    parent="${parent/#\~/$HOME}"
    [ -d "$parent" ] || { echo "no such directory: $parent" >&2; return 1; }
    [[ $dest == /* ]] || dest="${parent%/}/$dest"                # an absolute -o wins
  fi
  [ -e "$dest" ] && { echo "$dest already exists" >&2; return 1; }

  copt=(--filter=blob:none --no-checkout)                        # no file contents, no working tree yet
  [ "$depth" != 0 ] && copt+=(--depth "$depth")
  [ -n "$branch" ]  && copt+=(--branch "$branch")
  git clone "${copt[@]}" "$url" "$dest" || return 1

  _gitsprs_pick || { rm -rf -- "$dest"; return 1; }              # failed pick -> don't leave a husk behind

  [ "$nogit" = 1 ] && rm -rf -- "$dest/.git"
  if [ "$nogitfiles" = 1 ]; then
    find "$dest" -type f \( -name .gitignore -o -name .gitattributes -o -name .gitmodules \) -delete
    find "$dest" -type d -name .github -prune -exec rm -rf {} +
  fi

  [ "$flat" = 1 ] && { _gitsprs_flatten || { rm -rf -- "$dest"; return 1; }; }   # last, so the cleanup above still sees real paths

  count=$(find "$dest" -path "$dest/.git" -prune -o -type f -print | wc -l)
  size=$(du -sh "$dest" | cut -f1)
  echo "done: $count file(s), $size -> $dest"
}

# tab completion: flags after "-", directories after -C / -o
_gitsprs_complete() {
  local cur="${COMP_WORDS[COMP_CWORD]}" prev="${COMP_WORDS[COMP_CWORD-1]}"
  case "$prev" in
    -C|--dir|-o|--out) mapfile -t COMPREPLY < <(compgen -d -- "$cur"); return ;;
  esac
  [[ $cur == -* ]] && mapfile -t COMPREPLY < <(compgen -W "-b --branch -C --dir -o --out -d --depth -t --type -x --exclude -n --no-hidden -G --no-git --no-gitfiles -f --flat -h --help" -- "$cur")
}
complete -o filenames -F _gitsprs_complete gitsprs
# ------------------------------------------------------------------------------------------


# ---- GitHub account switcher -------------------------------------------------------------
# profile name -> key filename in ~/.ssh   (add a line per account)
export SSH_AUTH_SOCK="$HOME/.ssh/gh-agent.sock"   # one agent shared by all terminals

_gh_agent() {
  ssh-add -l >/dev/null 2>&1
  if [ $? -eq 2 ]; then                            # no agent reachable -> start one
    rm -f "$SSH_AUTH_SOCK"
    ssh-agent -a "$SSH_AUTH_SOCK" >/dev/null
  fi
}                                                  # <- this was missing

# profile name -> key filename in ~/.ssh   (add a line per account)
declare -A GH_KEYS=(
  [sonar]=id_ed25519_SonarSNU
  [portabella]=id_ed25519_Cheeba
# [work]=id_ed25519_work
)

ghs() {
  _gh_agent
  case "$1" in
    "")       ssh-add -l ;;                                  # what's unlocked now
    off|lock) ssh-add -D ;;                                  # lock everything now
    ls)       printf '%s\n' "${!GH_KEYS[@]}" | sort ;;       # list profiles
    *)
      local key="$HOME/.ssh/${GH_KEYS[$1]}"
      if [ -z "${GH_KEYS[$1]}" ] || [ ! -f "$key" ]; then
        echo "unknown profile or missing key file: $1"; return 1
      fi
      ssh-add -D 2>/dev/null                                 # lock all others first
      ssh-add -t "${2:-4h}" "$key" ;;                        # unlock this one
  esac
}
complete -W "ls off lock ${!GH_KEYS[*]}" ghs                 # tab completion

alias llock='ghs off && vlock' # so vlock locking the terminal also off the ssh credential
# ------------------------------------------------------------------------------------------


# ---------- Quick aliases -----------------------------------------------------------------

#vscode path
alias code='code --profile "Minima"'

#Update OS
alias updateos='sudo apt update && sudo apt full-upgrade -y'

# bat for cat
alias bat='batcat'

#Ver. check 
alias osinf='batcat /etc/os-release'

#Bash setting confing
alias bashrc='nvim ~/.bashrc'

#fd-find
alias fd='fd-find'

#Sonarcove cd from WSL
alias Scove="nvim /mnt/d/SonarCove/"

#Windows User cd from WSL
alias lyto="nvim /mnt/c/Users/4lyto"

#Wezterm config edit
alias wzterm="nvim /mnt/c/Users/4lyto/.wezterm.lua"

# Automatically converts and navigates to a copied Windows path in WSL
cw() {
    # Strip quotes if they exist, then convert using wslpath
    local clean_path=$(echo "$1" | tr -d '"')
    cd "$(wslpath "$clean_path")"
}

# WSL window path helper i.e: w 'insert command'
w() {
    local cmd="$1"
    local win_path=$(echo "$2" | tr -d '"')
    local wsl_path=$(wslpath "$win_path")
    
    # Run the command with the converted path and any remaining arguments
    "$cmd" "$wsl_path" "${@:3}"
}

# --------------------------------------------------------------------------------
