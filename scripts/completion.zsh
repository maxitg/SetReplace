#compdef performanceTest.wls test.wls

# Installed by installCompletion.sh, so it uses the files next to the script that is being completed.

_setReplaceCommits() {
  local -a commits
  commits=(HEAD ${(f)"$(git -C ${root} for-each-ref --format='%(refname:short)' refs/heads refs/remotes refs/tags)"})
  compadd "$@" -a commits
}

local root=${${~words[1]}:h}
local -a performanceTests=(${root}/PerformanceTests/*.wl(N:t:r))

case ${service} in
  performanceTest.wls)
    _arguments \
      '(-fpr --false-positive-rate)'{-fpr,--false-positive-rate}'[limit false changes]:rate:(0.3% 1% 5%)' \
      '(-fnr --false-negative-rate)'{-fnr,--false-negative-rate}'[limit missed changes]:rate:(0.1% 1% 5%)' \
      '(-t --tests)'{-t,--tests}'[only run some tests]:tests:_values -s , tests ${performanceTests}' \
      '(- *)'{-h,--help}'[show help]' \
      '1:old commit:_setReplaceCommits' \
      '2:new commit:_setReplaceCommits' \
      '3:target:(5% 10% 25% 50%)'
    ;;
  test.wls)
    _arguments \
      '(-lip --load-installed-paclet)'{-lip,--load-installed-paclet}'[test the installed paclet]' \
      '(-dp --disable-parallelization)'{-dp,--disable-parallelization}'[only use one kernel]' \
      "*:tests:(${root}/Tests/*.wlt(N:t:r))"
    ;;
esac
