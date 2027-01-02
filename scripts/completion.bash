# shellcheck shell=bash
# Installed by installCompletion.sh, so it uses the files next to the script that is being completed.

_setReplaceCompletion() {
  local script=${COMP_WORDS[0]} word=${COMP_WORDS[COMP_CWORD]} previous=${COMP_WORDS[COMP_CWORD - 1]}
  local root words position=0 i
  root=$(dirname "${script/#\~/${HOME}}")

  if [[ ${script} == *performanceTest.wls ]]; then
    for ((i = 1; i < COMP_CWORD; i++)); do
      case ${COMP_WORDS[i]} in
      -fpr | --false-positive-rate | -fnr | --false-negative-rate | -t | --tests) i=$((i + 1)) ;;
      *) position=$((position + 1)) ;;
      esac
    done
    case ${previous} in
    -fpr | --false-positive-rate) words='0.3% 1% 5%' ;;
    -fnr | --false-negative-rate) words='0.1% 1% 5%' ;;
    -t | --tests) words=$(basename -s .wl "${root}"/PerformanceTests/*.wl) ;;
    *)
      if [[ ${word} == -* ]]; then
        words='-fpr --false-positive-rate -fnr --false-negative-rate -t --tests -h --help'
      elif ((position < 2)); then
        words="HEAD $(git -C "${root}" for-each-ref --format='%(refname:short)' refs/heads refs/remotes refs/tags)"
      elif ((position == 2)); then
        words='5% 10% 25% 50%'
      fi
      ;;
    esac
  elif [[ ${word} == -* ]]; then
    words='-lip --load-installed-paclet -dp --disable-parallelization'
  else
    words=$(basename -s .wlt "${root}"/Tests/*.wlt)
  fi

  # shellcheck disable=SC2207 # mapfile needs bash 4, and macOS has bash 3.2.
  COMPREPLY=($(compgen -W "${words}" -- "${word}"))
}

complete -F _setReplaceCompletion performanceTest.wls test.wls
