set(_link_libraries SetReplace ${GTEST_LIBRARIES})

add_executable(Parallelism_test Parallelism_tests.cpp)
add_executable(HypergraphSubstitutionSystem_test HypergraphSubstitutionSystem_test.cpp)
add_executable(TokenMatcher_test TokenMatcher_test.cpp)
add_executable(HypergraphEvolution_test HypergraphEvolution_test.cpp)
add_executable(SetSubstitutionSystem_test SetSubstitutionSystem_test.cpp)
add_executable(profile_tests profile_tests.cpp)

target_link_libraries(Parallelism_test ${_link_libraries})
target_link_libraries(HypergraphSubstitutionSystem_test ${_link_libraries})
target_link_libraries(TokenMatcher_test ${_link_libraries})
target_link_libraries(HypergraphEvolution_test ${_link_libraries})
target_link_libraries(SetSubstitutionSystem_test ${_link_libraries})
target_link_libraries(profile_tests ${_link_libraries})

# This command only takes a single target.
foreach(_test
    Parallelism_test HypergraphSubstitutionSystem_test TokenMatcher_test HypergraphEvolution_test
    SetSubstitutionSystem_test profile_tests)
  gtest_discover_tests(${_test})
endforeach()
