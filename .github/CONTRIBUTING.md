[![Discord](https://img.shields.io/discord/761616685173309481?logo=Discord)](https://discord.setreplace.org)

First, thanks for contributing! :thumbsup:

These are the guidelines designed to make the development smooth, efficient, and fun for all of us. But remember, we are
the ones who write them, and _anybody_ is welcome to propose changes. Just open a pull request.

There are fundamentally three kinds of things you can
contribute: [issues](#issues) ([reports](#weed-reports-something-is-not-working) and [ideas](#feature-suggestions))
, [code](#code), and [research notes](#research).

# Issues

## Weed reports (something is not working)

First off, while it's common to call problems with the code "bugs", we call them _weeds_ here instead (kudos
to [@aokellermann](https://github.com/aokellermann)). That's because using the word "bug" in a negative context
implicitly sends a message that _bugs_ (aka insects) are someone bad and should be squashed. We don't agree with that
sentiment, as _bugs_ :ant: :beetle: :spider: are living creatures who deserve moral consideration. Hence, let's leave "
bugs" alone, and go _weed whacking_.

Note that the weeds in function repository functions should be reported on the function repository website rather than
here.

To report a weed, follow these steps:

1. Go to the [Issues page](https://github.com/maxitg/SetReplace/issues), and use the search to check if the weed you
   have encountered is in the list already. If it is, and it was not getting much attention lately, the best you can do
   is to comment that you care about it being fixed, and to leave the example you have encountered that's not working (
   if it's not similar to ones already there).
2. If the weed is not in the list, click "New issue", and then "Get started" next to the "Weed report".
3. Fill in all the fields including:
   - Brief description in natural language.
   - The line of Wolfram Language code that results in unexpected behavior (or a screenshot if the weed is in the UI).
   - The actual output you are getting.
   - The output you expect to see.
   - The output of `SystemInformation["Small"]` and `$SetReplaceGitSHA`.
   - If the weed appears randomly and is not easy to reproduce, add details about how often and in what circumstances
     you encounter it.

4. If you have a Mathematica notebook with more details, you can attach it to the issue, just compress it to a `ZIP`
   file first.
5. Click "Submit new issue".
6. Your issue is now on the list, and a developer will look at it if/when they have a chance. But if it does not get any
   attention, the best you can do is to [fix it yourself](#code).

Also, please understand that mistakes happen and are unavoidable. We never blame people for unintentional mistakes in
this project. Instead, we improve our development process to minimize the probability of mistakes in the future.

## Feature suggestions

If you have an idea to improve an existing function, add a property to `WolframModel`, or add a new function that does
not currently exist, you can suggest it by creating a feature request. There are no guarantees, but someone might
implement it if they like the idea. You are welcome to suggest research ideas as long as they are directly related to
the models implemented in _SetReplace_.

The process is similar to weed reports, just use the "Feature request" option instead. Don't include any version
information in feature requests.

## Types and Labels

It is helpful to add the type and [labels](https://github.com/maxitg/SetReplace/labels) to your issue.
This makes it easier for developers to find something they are interested in and comfortable working with.

First, assign the _type_ to your issue (PRs don't support types as of Dec 2026):

- `Feature`: new functionality, or change in existing functionality.
- `Weed`: something isn't working.
- `Test`: new tests for existing functionality.
- `Documentation`: adds or changes documentation for existing functionality.
- `Optimization`: does not change functionality but makes code faster.
- `Convenience`: syntax improvements that don't significantly change functionality.
- `Design`: has to do with the visual style only.
- `Refactor`: does not change functionality, but makes the code better organized or more readable.
- `Research`: introduces new ideas about the structure of the models themselves ([research note](#research) proposals
  will typically have this type).

For labels, we have several categories corresponding to different colors.
These should be attached to both issues and PRs.
First, _component_:

- `evolution`: modifies code for running the evolution of the model.
- `analysis`: adds or changes evolution analysis tools, e.g., `WolframModelEvolutionObject` properties.
- `exploration`: enumeration, generation, or search for particular rules.
- `visualization`: has to do with visualization code, such as `HypergraphPlot`.
- `physics`: explores a connection with known physics. Would typically only be used with some `Research` proposals.
- `utilities`: has to do with utility functions such as `WolframModelRuleValue`, `HypergraphUnifications`, etc.
- `infrastructure`: has to do with changes to the development process, e.g., build scripts, CI, testing utilities.

It is also helpful to specify the language one expects to use to solve the issue. This helps developers to find issues
they are comfortable working with.
The current choices include `c++`, `wolfram language`, and `english` (e.g., for research documents).

Also, one of the following may be used:

- `critical`: a weed that severely breaks functionality.
- `breaking`: introduces changes that could break existing code.

In addition, please specify other metadata available on GitHub, such as issue dependencies (blocked by and blocking).

# Code

If you would like to contribute code, thanks again! :tada: :balloon: :tada:

In the sections below, we describe our [development process](#development-process)
, [the code structure](#code-structure), and [our code style rules](#code-style). However, if you are unsure about
something, don't let these rules deter you from opening pull requests! If something is missing, or if there are issues
with the code style, someone will help you fix them during code review.

## Development process

Each change to the code must fundamentally pass through 5 steps, more or less in that
order: [writing code](#writing-code), [opening a pull request](#opening-a-pull-request),
passing [automated tests](#automated-tests), passing [code review](#code-review), and [merging the PR](#merging).

### Building in-place

The main workflow we recommend is what we are calling an "in-place build". This largely happens automatically when you
load the _SetReplace_ package by calling `Get["~/git/SetReplace/Kernel/init.m"]` or equivalent. If the C++ library (*
libSetReplace*) has not already been built, it will automatically be built for you, and the resulting libraries placed
in the `LibraryResources` subdirectory of the repository root.

If you later modify the C++ code and call `Get[...]` again, the library will be automatically rebuilt, and hot-loaded
into your current Mathematica session (you do not need to run `Quit[]`). Moreover, builds of the library will be cached
based on the hash of the C++ code, making it easy to switch quickly between several library versions (say, in different
Git branches).

If you wish to invoke the library build process _directly_, you run the following on the command line:

```bash
cd ~/git/SetReplace
./build.wls
```

Remember that you can run the test suite anytime you want, by running:

```bash
cd ~/git/SetReplace
./test.wls
```

Doing so will automatically rebuild the library, if necessary.

### Build Paclets

You may occasionally want to build and install a paclet from the current state of the repository. This will package
together all the Wolfram Language source code, along with the library, and various metadata, into a single ".paclet"
file, which has an automatically computed version number associated with it.

To simply build the paclet, without installing it, just run:

```bash
cd ~/git/SetReplace
./pack.wls
```

This will automatically build the library if needed and produce a paclet file, placing it in the `BuiltPaclets`
directory.

If you wish to also install the paclet you've built, you can run the following (instead of the step above, not in
addition to it):

```bash
cd ~/git/SetReplace
./install.wls
```

The paclet will be installed in your system, replacing any existing version of the paclet you may have. This will allow
you to load the paclet in the future by running simply ``Get["SetReplace`"]``.

### Writing code

In addition to the code itself, each pull request should include unit tests and documentation.

To help you get started, see how the code is [organized](#code-structure) and our notes on [code style](#code-style).
Also, we are keeping dependencies to a minimum to make the paclet as easy to compile and run as possible. So, avoid
adding dependencies if at all possible. That includes Wolfram Function Repository functions. Even though they don't
require installation, most of them are not stable enough for use in _SetReplace_. Also, using them may result in
unexpected behavior as they can be updated independently of _SetReplace_, and there is no way to enforce a specific
version. They also require an Internet connection in a way that's hard to control. If you still think adding a
dependency is worth it, please open a feature request first to discuss it. If you need functionality from a resource
function, you are always welcome to add the function to _SetReplace_, but you will have to improve it to follow the same
quality standards as the rest of the code.

The purpose of unit tests is to catch future regressions. They are particularly important if you are implementing a weed
fix, as it is crucial to make sure the weed you are fixing is not going to return in the future. And if you are
implementing a new function, unit tests should cover not only the functionality but also the behavior in case the
function is called with invalid arguments. Each function should have at least some unit tests; there is a test in
[meta.wlt](/Tests/meta.wlt) to enforce that. However, if a test is unlikely to ever catch a regression, because it only
restates the code, or because it relies on the internal implementation so that it cannot distinguish between a
regression and a refactor, it probably shouldn't exist.

If sharing variables among multiple tests, use [`With`](https://reference.wolfram.com/language/ref/With.html) instead
of [`Module`](https://reference.wolfram.com/language/ref/Module.html) or global assignment, because otherwise, variables
will not appear resolved in the command line error message if the test fails (which makes it harder to weed whack).
Also, try to avoid large inputs and outputs for the tests, if at all possible (by, for example,
replacing `VerificationTest[large1[], large2[]]` with `VerificationTest[large1[] === large2[]]`).

You should also modify the [README](/README.md) or the corresponding files in the Documentation directory if you are
implementing new functionality, or causing any outputs there to change.

If you are working with agents, please make sure commits have the 'Co-authored-by' footers, including the exact model
and version.
PRs that don't include all co-authors (humans or AI alike) will not be accepted for academic integrity reasons.

**Never put notebooks (.nb files) in the repository**, as they, even though text files, are not human readable, cannot
be reviewed line-by-line, and are guaranteed to cause conflicts, which would be almost impossible to resolve. In
fact, `.nb` files are listed in the `.gitignore` file precisely so that you cannot accidentally add them.

### Opening a pull request

Each pull request message should include motivation, information on what was changed, optional comments for the reviewer
about the implementation, and **examples**, including screenshots if the output is
a [`Graphics`](https://reference.wolfram.com/language/ref/Graphics.html) object. The goal of the message is to reduce
the total time it takes to read the message and the code, or to say something the code doesn't. So, don't make it
longer than it needs to be. If your pull request closes an existing issue (as it generally should, as it's best to
discuss your changes before implementing them), reference that issue in your pull request message. For an example of a
good pull request message, see [#268](https://github.com/maxitg/SetReplace/pull/268).

Next, assign the labels.
The convention for labels is the same as for [issues](#types-and-labels), and usually, labels will be the same as in the
issue the pull request is closing or working toward.

Next, assign a reviewer to your pull request. Ideally, it should be someone who has recently edited the same files. If
in doubt, assign to [@maxitg](https://github.com/maxitg).

It is essential to keep your pull requests as small as possible (definitely under 1000 lines, preferably under 500
lines). Keeping them small streamlines the review process and makes it more likely your changes will find their way into
master, as it's always possible you will get distracted and won't be able to finish one giant pull request. It also
helps keep your pull requests up-to-date with master, which is useful because master's changes might introduce conflicts
or break your code.

### Automated tests

To run the tests, `cd` to the repository root, and run `./test.wls` from the command line. Note that `./test.wls` will
automatically rebuild _libSetReplace_ for you before running the tests if your _libSetReplace_ is out of date (for
example, if you changed some C++ files but you did not either `Get` _SetReplace_ or run `./build.wls`). If everything is
ok, you will see `[ok]` next to each group of tests, and "Tests passed." message at the end. Otherwise, you will see
error messages telling you which test inputs failed and for what reason.

The `test.wls` script accepts various arguments. Running `./test.wls testfile`, where `testfile` is the name (without
trailing `.wlt`) of a test file under the `Tests` directory, will limit the test run to only that file. With the
`--load-installed-paclet` (or `-lip`) flag, the script will load the _installed paclet_ instead of the local codebase.
With the `--disable-parallelization` (or `-dp`) flag, you can disable the use of parallel sub-kernels to perform tests.
Using parallel sub-kernels will accelerate running the entire test suite, so it is the default behavior, but if you are
running only a single test file with a small number of tests, the startup time of the sub-kernels can outweigh any
speedup they give, and so `--disable-parallelization` will improve performance.

To run only a part of the tests in a file, add a range of parts: `./test.wls testfile:1-3/12` splits the tests into 12
interleaved parts, and runs the first three. The numbering restarts in every test group, so a group with a single test
only runs in part 1. To run each test exactly once with several such commands, they need to generate the same list of
tests, so its generation should be deterministic. Random functions evaluated in the main kernel are seeded automatically
if a part is specified.

We have a CI that automatically runs tests for all commits on all branches except master, which only gets commits that
the [merge queue](#merging) has already tested (kudos to [Circle CI](https://circleci.com) for providing free resources
for this project). You need collaborator access to run the CI. If you don't have such access yet, the reviewer will run
it for you.

We have a
workflow ([example](https://app.circleci.com/pipelines/github/maxitg/SetReplace/1452/workflows/75b2a72b-c36e-43e2-bb51-2ff0e690e64c))
that builds a paclet (in wolfram-language-paclet-test) with libraries for Linux (linux-build and linux-arm64-build), Mac
(macos-build) and Windows (windows-build) and runs both C++ (cpp-test and cpp-arm64-test) and Wolfram Language
(wolfram-language-paclet-test) tests. The Linux libraries are built on Ubuntu 24.04 with GCC 13, and need glibc 2.34 or
newer.
wolfram-language-paclet-test packs the libraries of the build jobs with `./install.wls --skip-library-build` instead of
building its own. It runs in four parallel containers, and [test.sh](/.circleci/test.sh) selects the tests for each of
them. The slowest test file, hypergraphMatching, is shared between all four.

Your code must successfully complete all builds and pass all tests to be mergeable to master.

For commits on master, the CI only builds the paclet (in wolfram-language-paclet-build). These are the paclets we use for
releases, as the ones from other branches have different version numbers and commits.

In addition to correctness tests, we have a performance testing tool, which is currently in the early stage of
development, and only allows testing of the performance of the evolution. To use it, run in the repository root:

```bash
./performanceTest.wls oldCommit newCommit testCount
```

Here `oldCommit` and `newCommit` are the git SHAs or branch names which should be compared, and `testCount` determines
how many times to run each test for averaging (higher numbers decrease errors proportional to the square root, but take
linearly longer to evaluate).

A short-hand syntax is available as well, specifically, `./performanceTest.wls oldCommit newCommit` runs each test 5
times, `./performanceTest.wls oldCommit` compares the `HEAD` to the `oldCommit`, and `./performanceTest.wls` compares
the `HEAD` to `master`.

The tool will checkout other branches while testing, so don't use git/modify any files while it's running. Results
depend on the other activity happening on the machine, so do not perform any CPU-intensive tasks while running tests to
avoid introducing bias to the results.

As an example, test an optimization done to _libSetReplace_ by [@aokellermann](https://github.com/aokellermann):

```console
$ ./performanceTest.wls db6f15c7b4ae1be98be5ced0c188859e2f9eef29 8910175fe9be3847f96a1cf3c877a3b54a64823d

Testing db6f15c7b4ae1be98be5ced0c188859e2f9eef29
Build done.
Installed. Restart running kernels to complete installation.

Testing 8910175fe9be3847f96a1cf3c877a3b54a64823d
Build done.
Installed. Restart running kernels to complete installation.

Single-input rule                       15.2 ± 0.6 %
Medium rule                             6.6 ± 0.8 %
Sequential rule                         6.6 ± 1.4 %
Large rule                              8.7 ± 0.5 %
Exponential-match-count rule            23.7 ± 0.8 %
CA emulator                             0.42 ± 0.21 %
```

Note, percentages correspond to runtime difference compared to the `oldBranch`, so, e.g., a positive `67 %` means there
is a 3x improvement, whereas `-100 %` implies a 2x regression.

### Code review

First, if someone has assigned a `critical` pull request to you, please stop reading and review it as soon as possible (
understand what the issue is, and verify the fix works). Many people might be blocked by it right now.

Otherwise, please review within one or two days or give an ETA to the pull request author if that is not possible.

The main objectives for the code review:

1. Verify the code works (i.e., make sure you can reproduce examples in the pull request message).
2. Read the code, understand it, and see if you can spot any potential weeds/unnecessary slowdowns/issues with it (
   including issues with code style as our linters only check whitespace and line widths in the Wolfram Language
   code).
3. Check the pull request has unit tests and changes documentation if appropriate.

We use [Reviewable](https://reviewable.io) for code review, which greatly simplifies the tracking of comments (
Reviewable button should automatically appear on the bottom of pull requests). Please comment directly on the lines of
code.

If you are reviewing a pull request from a fork, CI will not run automatically. You can (and need to) still run it
manually, however, by pushing the changes to a new branch on GitHub. To do that, run the following where `123` is the
pull request number:

```bash
git fetch origin pull/123/head:pr/123
git checkout pr/123
git push -u origin pr/123
```

The CI will automatically run and will be linked to the existing pull request.

After you receive a review and work on the changes, please reply to the reviewer on Reviewable so that they know when to
look at your changes.

Last but not least, [be respectful](https://help.github.com/en/github/site-policy/github-community-guidelines), and give
constructive criticism. Don't just say something is bad, say how to improve it.

### Merging

Generally speaking, the author of the pull request should be the one merging it. However, if you don't yet have
collaborator access to the repository, you will have to ask someone else to do it.

We merge pull requests with [Trunk Merge Queue](https://docs.trunk.io/merge-queue). First, _**make sure the title and
message of your pull request are up to date**_, as they become the commit message. Then, add it to the queue in one of
these ways:

- Check the box in Trunk's comment on the pull request.
- Click "Add to Merge Queue" on the pull request page, which needs Trunk's
  [browser extension](https://docs.trunk.io/merge-queue/browser-extensions) for Chrome or Firefox.
- Run `./trunk merge 123`, where `123` is the pull request number. Log in with `./trunk login` first.

The extension and `./trunk` need a Trunk account that is a member of our Trunk organization.

You don't need to wait for the checks or the approval, Trunk will do that for you. It then tests your changes on top of
the latest master and the pull requests ahead of yours in the queue, and merges them if everything passes. So, you don't
need to rebase if your pull request is merely behind master, only if it has conflicts. Congratulations! :tada: Your
changes are now in and will be included in the next release.

Trunk keeps its comment up to date, so you can see there if the pull request is in the queue. If the tests fail, Trunk
removes it from the queue and adds the details to the comment. If the failure has nothing to do with your changes (e.g.,
a CI outage), add the pull request to the queue again. To remove it from the queue yourself, click "Remove" in the
extension or run `./trunk merge cancel 123`. If you can't use either, comment `/trunk cancel`.

## Code structure

The most important components of the package are the [Wolfram Language code](#wolfram-language-code)
, [C++ code](#libsetreplace), [tests](#tests), [documentation](#documentation), [various scripts](#scripts),
and [dependencies](#dependencies).

### Wolfram Language code

The Wolfram Language code, which constitutes most of the package, lives in the [Kernel](/Kernel) directory. We use
the [new-style package structure](https://mathematica.stackexchange.com/a/176489/46895).

Specifically, [init.m](/Kernel/init.m) is loaded first, followed by the rest of the files which are picked up
automatically. Generally, each public Wolfram Language symbol would go to a separate file except for tiny ones (like
constants), or huge functions that rely on other internal symbols (like [`WolframModel`](/Kernel/WolframModel.m)).

Each file should start with a ``Package["SetReplace`"]`` line, followed by lines of the
form `PackageExport["PublicSymbolName"]` for publicly available symbols, and `PackageScope["PackageSymbolName"]` for
private symbols that need to be used in other files. The symbols not included in either of these declarations are only
available in that specific file.

Note these declarations are macros, not Wolfram Language code, so you have to put each one of them on a separate line,
and you cannot use them with Wolfram Language code, like mapping them over
a [`List`](https://reference.wolfram.com/language/ref/List.html).

Your public symbols should also include a `usage` message, which should be created with
the [`SetUsage`](https://github.com/maxitg/SetReplace/blob/7f89c5103cae6a7c1d21b967973811fdeacfd63b/Kernel/GeneralizedGridGraph.m#L9)
function. For more information, see ``?GeneralUtilities`SetUsage``. Please use full descriptive names for the arguments
in your usage message.

Further, public symbols must
include [`SyntaxInformation`](https://reference.wolfram.com/language/ref/SyntaxInformation.html),
see [an example](https://github.com/maxitg/SetReplace/blob/415f965bd228b119185c1ef05e55fe893103d69b/Kernel/WolframModel.m#L29)
for `WolframModel`.
Also please name the patterns in `SyntaxInformation`. If you do that, you can turn
`"HighlightMissingArgumentsWithTemplate" -> True` in the options inspector and get a helpful hint about the arguments in
the Front End (`Null` has to do with options, and unfortunately renaming them causes the corresponding template to be
displayed if no options are specified):

<img src="/Documentation/Images/HighlightMissingArgumentsWithTemplate.png"
     width="362.4"
     alt="In[] := WolframModel[rules, init, stepSpec, property, Null]">

Functions must handle invalid inputs correctly. For example, if you try to evaluate

<img src="/Documentation/Images/ArgumentChecks.png"
     width="469"
     alt="
       In[] := WolframModel[1 -> 2, 1]
       [...] WolframModel: The initial state specification 1 should be a List.
       Out[] = WolframModel[1 -> 2, 1]
     ">

you would get a helpful error message. If we did not do any checks here, we would instead have the code go haywire:

<img src="/Documentation/Images/NoArgumentChecks.png"
     width="582"
     alt="
       In[] := WolframModel[1 -> 2, 1]
       [...] First: Nonatomic expression expected at position 1 in First[2].
       [...] First: Nonatomic expression expected at position 1 in First[0].
       ... (many more errors) ...
     ">

and the function would not even terminate, which is confusing and hostile to the user.

One way to implement such argument checking is to make special `valid*Q` functions, which would check each argument
before running the function. This approach could work well for small functions. Still, it's not an ideal way to do it
because sometimes the validity of the arguments can only be detected deep in the evaluation logic, and the validation
function would be too complicated and lead to code duplication.

A better approach is to setup the function to catch exceptions, i.e.,

```wl
MakeUniverse[args___] := ModuleScope[
  result = Catch[makeUniverse[args]];
  result /; result =!= $Failed
]
```

and parse the inputs lazily, printing a message, and throwing an exception if something is wrong:

```wl
failUniverse[badUniverse_] := (
  Message[MakeUniverse::bad, badUniverse];
  Throw[$Failed]
)
```

This way, the error can occur arbitrarily deep in the function logic, and it would still be easy to immediately abort
and return the function unevaluated.

---

The main dispatch function of _SetReplace_ is the
package-scope [`setSubstitutionSystem`](/Kernel/setSubstitutionSystem.m). It is essentially the generic evolution
function. It is used by [`WolframModel`](/Kernel/WolframModel.m), [`SetReplace`](/Kernel/SetReplace.m)
, [`SetReplaceAll`](/Kernel/SetReplaceAll.m), etc.

[`setSubstitutionSystem`](/Kernel/setSubstitutionSystem.m) parses the options (except
for [`WolframModel`](/Kernel/WolframModel.m)-specific ones), and uses one of the method
functions, [`setSubstitutionSystem$cpp`](/Kernel/setSubstitutionSystem$cpp.m)
or [`setSubstitutionSystem$wl`](/Kernel/setSubstitutionSystem$wl.m) to run the evolution.

[`setSubstitutionSystem$wl`](/Kernel/setSubstitutionSystem$wl.m) is the pure Wolfram Language implementation, which is
more general (it supports arbitrary pattern rules and disconnected rules), but less efficient.

[`setSubstitutionSystem$cpp`](/Kernel/setSubstitutionSystem$cpp.m) on the other hand is the LibraryLink interface to [*
libSetReplace*](#libsetreplace), which is the C++ implementation of Wolfram models.

If you'd like to implement a small utility useful throughout the package (but not accessible externally), put it
in [utilities.m](/Kernel/utilities.m).

### libSetReplace

_libSetReplace_ is the C++ library that implements the `"LowLevel"` method of [`WolframModel`](/Kernel/WolframModel.m).
It lives in [`libSetReplace`](/libSetReplace) directory, and there is also the [Xcode project](/SetReplace.xcodeproj)
for it. [`WolframLanguageAPI.cpp`](/libSetReplace/WolframLanguageAPI.cpp) and
[`WolframLanguageAPI.hpp`](/libSetReplace/WolframLanguageAPI.hpp) implement the interface with Wolfram Language code.

The C++ implementation keeps an index of all possible rule matches and updates it after every replacement. The
reindexing algorithm looks only at the local region of the graph close to the rewrite site. Thus time complexity is
linear with the number of events and does not depend on the graph size as long as vertex degrees are small. The downside
is that it has exponential complexity (both in time and memory) in the vertex degrees because an exponential number of
matches might exist in that case. Currently, it also does not work for non-local rules (i.e., rule inputs that do not
form a connected hypergraph) and rules that are not hypergraph rules (i.e., pattern rules that have non-trivial nesting
or conditions).

Every time the `"LowLevel"` implementation of [`WolframModel`](/Kernel/WolframModel.m) is called, an instance of class
[`HypergraphSubstitutionSystem`](/libSetReplace/HypergraphSubstitutionSystem.hpp) is created.
[`HypergraphSubstitutionSystem`](/libSetReplace/HypergraphSubstitutionSystem.hpp) in turn uses
the [`HypergraphMatcher`](/libSetReplace/HypergraphMatcher.hpp) class to perform the matching of hypergraph tokens to
rule inputs. [This class](/libSetReplace/HypergraphMatcher.cpp) is the core of _SetReplace_.

#### Compile C++ library with CMake

The _libSetReplace_ library can be used outside of Wolfram Language. It provides a CMake project for easy interaction
with the C++ ecosystem. To compile the core library using CMake:

```bash
mkdir build && cd build
cmake ..
cmake --build .
```

By default, the build type is set to Release. To use Debug, set `-DCMAKE_BUILD_TYPE=Debug`.

If configuring for Visual Studio on Windows, the Visual Studio solution with both Debug and Release configs will be
created. Then, to build Release, replace the third line in the above with:

```bash
cmake --build . --config Release
```

Options available for CMake:

- `SET_REPLACE_BUILD_TESTING`:
  Enable cpp testing using googletest, which is downloaded at build time. This is not supported on Windows at this time.

- `SET_REPLACE_ENABLE_ALLWARNINGS`:
  For developers and contributors. Useful for continuous integration. Add compile options to the targets enabling extra
  warnings and treating warnings as errors.

- `SET_REPLACE_EXTRA_COMPILE_OPTIONS`:
  Add extra compilation options in addition to ones added by using the options above.

- `SET_REPLACE_COMPILE_OPTIONS_OVERRIDE`:
  Set all compilations options directly.

For example, to build _libSetReplace_ with tests, replace the second line in the above with

```bash
cmake .. -DSET_REPLACE_BUILD_TESTING=ON
```

Then, after building, you can run the tests using the binaries in `libSetReplace/test/`.

#### Using SetReplace in third-party CMake projects

If a third-party project wants to use `SetReplace`, it is enough to write in their `CMakeLists.txt`:

```cmake
add_library(foo ...)

find_package(SetReplace)
target_link_libraries(foo SetReplace::SetReplace)
```

and provide to their CMake project the CMake variable: `SetReplace_DIR` pointing to the file `SetReplaceConfig.cmake`.
This file can be found in the build directory of SetReplace, or in the `$CMAKE_INSTALL_PREFIX/lib/cmake/SetReplace` if
the project was installed.

### Tests

Tests live in the [Tests folder](/Tests). They are technically .wlt files, but they contain more structure.

Each file consists of a single [`Association`](https://reference.wolfram.com/language/ref/Association.html):

```wl
<|"FunctionName" -> <|"init" -> ..., "tests" -> {VerificationTest[...], ...}, "options" -> ...|>, ...|>
```

`"FunctionName"` is the name of a test group. It's what appears in the command line output of the test script to the
left from `[ok]`. `"init"` is the code that runs before the tests. It usually contains definitions of test functions or
constants commonly used in the tests. `"tests"` is code, which if evaluated after `"init"` results in the
arbitrarily-nested structure of lists
of [`VerificationTest`](https://reference.wolfram.com/language/ref/VerificationTest.html)s. Finally, `"options"` is
currently only used to disable parallelization, which can be done by setting it to `{"Parallel" -> False}`.

Apart from [`VerificationTest`](https://reference.wolfram.com/language/ref/VerificationTest.html), there are other
convenience testing functions defined in [testUtilities.m](/Kernel/testUtilities.m). For example, `testUnevaluated` can
be used to test if the function returns unevaluated for given arguments. `testSymbolLeak` can check if internal symbols
are not garbage-collected during the evaluation. `checkGraphics` and `graphicsQ` can check if the `Graphics` objects are
valid (i.e., don't have pink background if shown in the Mathematica Front End). Since these are `PackageScope`
functions, they need to be used as, e.g., ``SetReplace`PackageScope`testUnevaluated[VerificationTest, args]``. To avoid
typing `PackageScope` every time, however, it is convenient to define them in `"init"` as, e.g.,

```wl
Attributes[Global`testUnevaluated] = {HoldAll};
Global`testUnevaluated[args___] := SetReplace`PackageScope`testUnevaluated[VerificationTest, args];
```

This way, the test itself can simply be defined as

```wl
testUnevaluated[
  MakeUniverse[42],
  {MakeUniverse::badUniverse}
]
```

Note that it's essential to test not only the functionality but also the behavior of the function in case it's called
with invalid (or missing) arguments.

The tests should be deterministic so that they can be easily reproduced. If the test cases are randomly generated, this
can be achieved by setting [`SeedRandom`](https://reference.wolfram.com/language/ref/SeedRandom.html).

If you want to implement performance tests, put them in the [`./performanceTest.wls` script](/performanceTest.wls)
instead of the [Tests directory](/Tests).

### Documentation

The _SetReplace_ documentation is contained in three places: [README.md](/README.md)
, [CONTRIBUTING.md](CONTRIBUTING.md) (this file), and the code comments.

Some things to note are:

- Large [README](/README.md) sections should include navigation bars in the beginning.
- All references to functions should be links, either
  to [the Wolfram Language documentation](https://reference.wolfram.com/language/) or to the corresponding section
  in [README](/README.md).
- The comments in the Wolfram Language code are encouraged, and the C++ code is documented
  using [Doxygen](http://www.doxygen.nl).

### Scripts

If you are using the _in-place_ workflow, you will typically only need to run the [test.wls](/test.wls) script, but this
section will describe the other scripts too.

The four main scripts of _SetReplace_ are:

- [build.wls](/build.wls), which builds _libSetReplace_ (if necessary)
- [test.wls](/test.wls), which first calls `build.wls`, then runs the full test suite.
- [pack.wls](/pack.wls), which first calls `build.wls`, then produces a `.paclet` file
- [install.wls](/install.wls), which first calls `pack.wls`, then installs the resulting `.paclet` file

All four scripts use functionality defined in the [DevUtils](/DevUtils) package.

Note that the `pack.wls` script will auto-generate the paclet version number based on the number of commits to master
from the checkpoint defined in [version.wl](/scripts/version.wl).

### Dependencies

Each row of this table is updated separately:

| Dependency                    | Declared in                                                                    |
| ----------------------------- | ------------------------------------------------------------------------------ |
| Docker images, including GCC  | [.circleci/config.yml](/.circleci/config.yml)                                  |
| CircleCI orbs (Windows image) | [.circleci/config.yml](/.circleci/config.yml)                                  |
| Xcode                         | [.circleci/config.yml](/.circleci/config.yml)                                  |
| Visual Studio (on that image) | [.circleci/config.yml](/.circleci/config.yml)                                  |
| CMake on CI                   | [.circleci/config.yml](/.circleci/config.yml)                                  |
| Minimum CMake version         | [CMakeLists.txt](/CMakeLists.txt)                                              |
| C++ standard                  | [CMakeLists.txt](/CMakeLists.txt)                                              |
| C++ libraries                 | [CMakeLists.txt](/CMakeLists.txt)                                              |
| LibraryLink headers           | [WolframLanguageAPI.hpp](/libSetReplace/WolframLanguageAPI.hpp)                |
| Python                        | [pyproject.toml](/pyproject.toml), [.trunk/trunk.yaml](/.trunk/trunk.yaml)     |
| Python packages               | [pyproject.toml](/pyproject.toml), [.trunk/trunk.yaml](/.trunk/trunk.yaml)     |
| uv                            | [setupPython.sh](/.circleci/setupPython.sh), [pyproject.toml](/pyproject.toml) |
| Trunk, linters, and Node      | [.trunk/trunk.yaml](/.trunk/trunk.yaml)                                        |

Comments that start with "To update, " explain what to change there and in other files. To list them, run:

```bash
git grep "To update, "
```

If you add a dependency, please add such a comment too, or, if the file can't have comments, put it in the closest file
that can. If it doesn't fit any row of the table, add a new one.

The built paclet also has [requirements](/README.md#dependencies):

| Requirement                | Declared in                                                    |
| -------------------------- | -------------------------------------------------------------- |
| Wolfram Language           | [PacletInfo.m](/PacletInfo.m)                                  |
| macOS                      | [CMakeLists.txt](/CMakeLists.txt)                              |
| glibc                      | linux-build in [.circleci/config.yml](/.circleci/config.yml)   |
| Visual C++ Redistributable | windows-build in [.circleci/config.yml](/.circleci/config.yml) |

Requirements should not include versions that no longer get security updates. Other than that, there is no need to raise
them just because a new version is available. But if a newer version of a requirement, the C++ standard, or CMake has a
feature you want to use, don't work around the old version. Raise it instead, in a separate pull request with the
`breaking` label. If you have to keep a workaround for an old version, say so in the pull request message.

## Code Style

We check the code style automatically with [Trunk](https://docs.trunk.io/code-quality), which runs formatters and
linters for C++, Bash, Markdown, YAML, and other files. For Wolfram Language code, it only fixes whitespace and checks
line widths, so please follow the rules [below](#wolfram-language).

To run it, call `./lint.sh`. The first run downloads Trunk and all linters, so you don't need to install anything. By
default, it only checks the files you changed. To check all files, use `./lint.sh --all`. To apply all fixes, including
formatting, without being asked, use `./lint.sh --fix`. The same checks run in CI for every pull request.

The first run also sets up two git hooks:

1. `pre-commit` formats any staged files before committing.
2. `pre-push` checks the changed files for formatting and linting errors before pushing.

To skip the hooks once, use `git commit --no-verify` or `git push --no-verify`. To disable a hook, add it to
`.trunk/user.yaml`, which is not committed:

```yaml
version: 0.1
actions:
  disabled:
    - trunk-fmt-pre-commit # or trunk-check-pre-push
```

### Python

Trunk runs Ruff for Python formatting and linting, including import sorting, and mypy in strict mode for type checking.
Annotate functions in both scripts and tests, use four-space indentation, and keep line widths within 120 characters.

Use the Python version pinned in [.python-version](../.python-version) and the uv version declared by
`tool.uv.required-version` in [pyproject.toml](../pyproject.toml). Run `uv sync --locked --managed-python` to install the
pinned interpreter and test dependencies, then `uv run --locked pytest` to run the Python tests. Pytest and its
dependencies are locked in [uv.lock](../uv.lock). CI creates the same `.venv` using
`.circleci/setupPython.sh`, independently of the Wolfram image's system Python. The CPU wrapper remains standard-library
only; to invoke it locally, use `uv run --locked ./.circleci/withCpuLimit.py COMMAND`.

Write pytest tests with typed fixtures and parametrization, and use modern Python annotations such as `list[str]` and
`Fraction | None`. Ruff and mypy target the project's Python version. Trunk's Python runtime is pinned in
[.trunk/trunk.yaml](../.trunk/trunk.yaml), which also supplies downloads missing from the plugin's runtime catalog.
Checkov's native dependencies also need a C compiler; on macOS, install the Xcode command-line tools.

### Wolfram Language

Unfortunately, there are no established style guidelines for Wolfram Language code. Here, the best rule is to try to be
consistent as much as possible with the existing _SetReplace_ code.

In addition to that, here are some more-or-less established rules:

- Keep line widths within 120 characters.
- Use at most a single empty line to separate code paragraphs (note, the Front End uses two by default, which should be
  manually fixed if you use the Front End for editing).
- Don't use section and cell definitions for comments, such as `(* ::Text:: *)`.
- Use spaces instead of tabs, and use 2 spaces for indentation.
- Put semicolons at the end of file-level expressions:

  ```wl
  F[x_] := x;
  ```

- Close code block function brackets on the new line (for functions such
  as [`Module`](https://reference.wolfram.com/language/ref/Module.html)
  , [`With`](https://reference.wolfram.com/language/ref/With.html)
  and [`If`](https://reference.wolfram.com/language/ref/If.html)):

  ```wl
  Module[{result = f[x]},
    result *= 2;
    result
  ]
  ```

  ```wl
  If[MatchQ[hypergraph, {__List}],
    Sort @ Union @ Catenate @ hypergraph
  ,
    Throw @ $Failed
  ]
  ```

- However, close the brackets of ordinary functions on the same line as the last argument:

  ```wl
  veryLongFunctionCall[
    longArgument1, longArgument2, longArgument3]
  ```

- The function arguments should either all go on the same line, or should each be put on a separate line (except for
  special cases where a large quantity of short arguments is used):

  ```wl
  hypergraphPlot[
      edges_,
      edgeType_,
      styles_,
      hyperedgeRendering_,
      vertexCoordinates_,
      vertexLabels_,
      vertexSize_,
      arrowheadLength_,
      maxImageSize_,
      background_,
      graphicsOptions_] := Catch[
        ...
      ]
  ```

- Avoid using [`Flatten`](https://reference.wolfram.com/language/ref/Flatten.html)
  and [`ReplaceAll`](https://reference.wolfram.com/language/ref/ReplaceAll.html) without explicit level arguments. That
  is because it is very easy to accidentally assume that the user's input is not
  a [`List`](https://reference.wolfram.com/language/ref/List.html) (e.g., a vertex name), even though it can be, in
  which case you would [`Flatten`](https://reference.wolfram.com/language/ref/Flatten.html) too much, and cause a weed.
  It is preferred to use [`Catenate`](https://reference.wolfram.com/language/ref/Catenate.html)
  and [`Replace`](https://reference.wolfram.com/language/ref/Replace.html) instead of these functions.
- Similar issue could happen with [`Thread`](https://reference.wolfram.com/language/ref/Thread.html), especially when
  used to thread a single element over multiple. For example, it is easy to assume naively that `Thread[x -> {1, 2, 3}]`
  would always yield `{x -> 1, x -> 2, x -> 3}`. Except, sometimes it might be called
  as `With[{x = {4, 5, 6}}, Thread[x -> {1, 2, 3}]]`.
- Use uppercase camel for public symbols, lowercase camel for internal (including PackageScope) symbols:

  ```wl
  PackageExport["WolframModelEvolutionObject"]

  PackageScope["propertyEvaluate"]
  ```

- Start global constants with `$`, whether internal or public, and tags (such as used
  in [`Throw`](https://reference.wolfram.com/language/ref/Throw.html)
  or [`Sow`](https://reference.wolfram.com/language/ref/Sow.html), or as generic enum labels) with `$$`. Global pure
  functions (defined as [`OwnValues`](https://reference.wolfram.com/language/ref/OwnValues.html)) should still be
  treated as ordinary (e.g., [`DownValues`](https://reference.wolfram.com/language/ref/DownValues.html)) functions and
  not start with `$`, unless they are public, in which case they should start with `$` and end with the word `Function`.
- Use the macros `ModuleScope` and `Scope` (defined in ``"GeneralUtilities`"``) instead of `Module` and `Block` (
  respectively) when defining functions of the form `f[x__] := (Module|Block)[...]`. The main benefit of using them is
  that there is no need to specify a list of local variables (i.e. `{localVar1, localVar2, ...}`) at the beginning, as a
  list of local variables will be automatically generated by looking for expressions of the form `Set` (`=`)
  or `SetDelayed` (`:=`) anywhere in the body of the function (See `?Scope`
  and [#460](https://github.com/maxitg/SetReplace/pull/460) for more information). For example:

  ```wl
  example[hypergraph1_, hypergraph2_] := ModuleScope[
    {vertexList1, vertexList2} = getVertexList /@ {hypergraph1, hypergraph2};
    If[Length @ hypergraph1 >= Length @ hypergraph2,
      size = Length @ hypergraph1,
      size = Length @ hypergraph2
    ];
  ]
  ```

  is expanded to:

  ```wl
  example[hypergraph1_, hypergraph2_] := Module[{vertexList1, vertexList2, size},
    {vertexList1, vertexList2} = getVertexList /@ {hypergraph1, hypergraph2};
    If[Length @ hypergraph1 >= Length @ hypergraph2,
      size = Length @ hypergraph1,
      size = Length @ hypergraph2
    ];
  ]
  ```

- In order to spot the difference between a compound expression and an "else" branch in an `If` expression, the
  following style is used:

  ```wl
  If[DuplicateFreeQ[destroyedExpressions],
    Sort[Complement[createdExpressions, destroyedExpressions]]
  ,
    Message[caller::multiwayState, Last[Keys[Sort[Counts[destroyedExpressions]]]]];
    Throw[$Failed]
  ]
  ```

  This also applies to other functions that expect compound expressions, e.g. `Catch`, `Check`, `Quiet`:

  ```wl
  Catch[
    Message[abc::def];
    x = 5;
  ,
    Exit[1]
  ]
  ```

### C++

The code should follow [Google C++ Style](https://google.github.io/styleguide/cppguide.html) guidelines, save for the
following exceptions:

- Maximum line length is 120 characters.
- Function and variable names, including const and constexpr variables, use lower camel case.
- Namespace and class names use upper camel case.
- C++ exceptions may be thrown.
- White space in pointer and reference declarations goes after the `*` or `&` character. For example:
  - `int* foo;`
  - `const std::string& string;`
- If splitting function arguments into multiple lines, each argument should go on a separate line.
- License, authors, and file descriptions should not be put at the top of files.
- Doxygen format is used for documentation.
- We use `.cpp` and `.hpp` extensions for source files.

We use [`clang-format`](https://clang.llvm.org/docs/ClangFormat.html) for formatting and
[`cpplint`](https://github.com/cpplint/cpplint) for linting C++ code.

If `cpplint` flags a portion of your code, please make sure it is adhering to the proper code style. If it is a false
positive or if there is no reasonable way to avoid the flag, you may put `// NOLINT` at the end of the line if there is
space, or `// NOLINTNEXTLINE` on a new line above if there is no space. For any usages of `// NOLINT` or
`// NOLINTNEXTLINE`, please describe the reason for its inclusion both in a code comment and in your pull request's
comments section.

If you want to disable formatting, use `// clang-format off` and `// clang-format on` around the manually formatted
code.

### Bash

We use [`shfmt`](https://github.com/mvdan/sh) for formatting and
[`shellcheck`](https://github.com/koalaman/shellcheck) for linting Bash code.

### Markdown

We are using GitHub-flavored Markdown for documentation and research notes.

We use [`prettier`](https://prettier.io) for formatting and [`markdownlint`](https://github.com/DavidAnson/markdownlint)
for linting Markdown text.

#### Manual image embedding

Images (e.g., of output cells) can be made by selecting the relevant cells in the Front End, copying them as bitmaps,
and saving them as .png files to [Documentation/Images](/Documentation/Images) (in the documentation) or to the Images
directory of the corresponding research note. They should then be inserted using the code similar to this:

```html
<img src="/Documentation/Images/image.png" width="xxx" alt="description" />
```

where the `width` should be computed as

```wl
Round[0.6 First @ Import["$RepoRoot/Documentation/Images/image.png", "ImageSize"]]
```

#### Markdown automation

The above process can be somewhat automated from within a notebook by using
the `RasterizePreviousInputOutputAndExportToMarkdown` function in the ``DevUtils` `` support package. To use this
workflow, first load DevUtils by running the following (where you should substitute the actual location of your *
SetReplace* repository):

```wl
Get["~/git/SetReplace/DevUtils/init.m"];
```

Next, find the input/output cell pair that you wish to include in your markdown. Then, create a new input cell _after_
the pair, containing the following code, and run it:

```wl
RasterizePreviousInputOutputAndExportToMarkdown["Documentation/Images/NameOfTargetFile.png"]
```

This will rasterize the previous _output_ cell, save the resulting image to the given location within the repository,
and produce a snippet of markdown code that contains the right image tag. In addition, the markdown will contain a code
block that contains the textual form of the preceding _input_ cell. You can copy-paste this markdown code into the
appropriate markdown file.

Note that for convenience, the relative directory "Documentation/Images/" will be automatically used if you do not
specify a directory for the image file.

If the image is too large, you can use the option "ColorMapLength" -> 10 (or below) to reduce the file size. You can
experiment with the value 10 to balance file size with accuracy.

Run `?RasterizePreviousInputOutputAndExportToMarkdown` to see more information and options, as well as related
rasterization functions.

# Research

We have recently started publishing research notes directly in _SetReplace_. These research notes should go to
the [Research](/Research) directory.

The idea here is to have a mini-"journal", where the peer review is implemented in the same way as code review, the
documents are organized as a wiki (by subject rather than by date), and can be updated any time.

We expect the same high level of quality here as in the rest of _SetReplace_. In particular, we should be reasonably
confident that everything written in the research notes is correct. This means:

- If you are discussing a hypothesis or speculation that is not necessarily correct, it should be explicitly mentioned
  in the text.
- If you rely on results of a computation, you can only use stable code to run that computation. This includes *
  SetReplace* and build-in Wolfram Language functions. However, it _**does not**_ include Wolfram Function Repository
  functions. If you need to rely on such functions' output, you will need to add similar functionality to _SetReplace_
  first.
- However, you can use Wolfram Function Repository functions for demonstration purposes in cases where their output can
  be easily verified by a reviewer.
- You are equally welcome to modify existing research notes as well as create new ones. You don't have to be the
  original author of the note to modify it (although it is a good idea to request a review from the original author).

Research notes should follow the same [development process](#development-process) as the rest of _SetReplace_ except for
tests. In particular, pull requests should still be kept under 500 lines and follow
the [Markdown formatting rules](#markdown).

That's all for our guidelines, now let's go figure out the fundamental theory of physics! :rocket:
