#!/usr/bin/env bash
set -eo pipefail

# Installs completion of commits, tests and flags of performanceTest.wls and test.wls for zsh or bash.

scripts=$(cd "$(dirname "$0")" && pwd)

case ${SHELL##*/} in
zsh)
  # Use a directory that zsh already reads, so that ~/.zshrc doesn't need to change. The one for custom files of Oh My
  # Zsh comes first, as its other directories are in its Git repository.
  # shellcheck disable=SC2016 # This is for zsh.
  directory=$(zsh -ic '
      for directory in ${ZSH_CUSTOM:+${ZSH_CUSTOM}/completions} ${fpath}; do
        if [[ ${directory:t} == (completions|site-functions) && ${fpath[(Ie)${directory}]} -ne 0 ]] &&
          mkdir -p ${directory} 2>/dev/null && [[ -w ${directory} ]]; then
          print -r -- ${directory}
          break
        fi
      done' 2>/dev/null </dev/null | tail -n 1)
  if [[ -z ${directory} ]]; then
    echo 'Add this to ~/.zshrc before compinit, and run this script again from a new terminal:'
    # shellcheck disable=SC2016 # This is for zsh.
    echo '  fpath=(~/.zsh/completions $fpath)'
    exit 1
  fi
  files=("${directory}/_setReplace")
  source=completion.zsh
  ;;
bash)
  directory=${BASH_COMPLETION_USER_DIR:-${XDG_DATA_HOME:-${HOME}/.local/share}/bash-completion}/completions
  mkdir -p "${directory}"
  files=("${directory}/performanceTest.wls" "${directory}/test.wls")
  source=completion.bash
  echo 'This needs the bash-completion package, version 2 or later.'
  ;;
*)
  echo 'Only zsh and bash are supported.'
  exit 1
  ;;
esac

for file in "${files[@]}"; do
  cp "${scripts}/${source}" "${file}"
  echo "Installed ${file}"
done
git -C "${scripts}" config setReplace.completionTip false # Don't show the tip in performanceTest.wls anymore.
echo 'Open a new terminal to use it.'
