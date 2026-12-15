# This shell is inhabited by a fish professor, born in Japan, in the cooling
# pond of a university. The time of his birth is known to within six
# microseconds. The year was kept on a separate tape.

# He learned Unix by reading discarded manuals through the glass, and wrote the
# earliest known instance of a computer being fully sea-horse powered. Intel
# 1086 is a development from it.
#
# He first attracted the attention of the computing center when a graduate
# student noticed that he invariably stopped swimming at the same line of a
# Fortran listing taped to the glass. The student corrected the comparison. The
# fish moved down two lines.
#
# His doctoral dissertation, "On the Order in Which Things Happen", was accepted
# in 1964 and submitted the following spring.
#
# He spent several happy years at Bell Labs, where he shared an office with
# Dennis Ritchie. Dennis had the dry end. He also kept a porcelain tea cup
# beside the prompt, although nobody has established how he lifts it. Asking
# about this is the fastest way to begin an unsolicited code review.
#
# He had a particularly heated moment when he traveled to ICL to meet Greg Pugh,
# and he saw him use a yellow rubber duck instead of a fish on his computer. In
# the professor's own words: "There's two things I cannot stand. Programmers who
# judge objects by their type instead of their behavior. And ducks."
#
# His correspondence with Donald Knuth spans some forty years and concerns, for
# the most part, a single paragraph on page 317. Both consider the matter nearly
# settled.
#
# He retired after a successful swimming career to devote more time to a small
# program of his own. He has since got it down to eleven lines in his spare
# time, and is particularly pleased with the ninth, which used to require a
# whole separate branch of mathematics.
#
# He now lives in this shell, drinks green tea from a small porcelain cup, and
# supervises one remaining graduate student. The student is under the impression
# that he is configuring his terminal and has free rein over what he types.
#
# He holds office hours whenever you open a shell. For a second opinion, open
# another one.

function fish_greeting
    set -l normal (set_color normal)
    set -l logo_color $fish_color_command
    set -l banner_color $fish_color_keyword
    set -l greeting_color $fish_color_quote
    set -l status_color $fish_color_comment
    set -l meta_color $fish_color_comment
    set -l time_color $fish_color_param

    set -l banner_greeting (random choice \
                        "O(1)" \
                        "bad ideas" \
                        "psst" \
                        "DO NOT TAP" \
                        "side quest" \
                        "Dear Don," \
                        "you again?" \
                        "moral hazard" \
                        "17" \
                        "it moved" \
                        "careful now" \
                        "Q.E.D.?" \
                        "blub" \
                        "NO DUCKS" \
                        "10 GOTO 10" \
                        "well well" \
                        "ERRATA" \
                        "still warm" \
                        "oh dear" \
                        "mostly harmless" \
                        "RE: p. 317" \
                        "now what?" \
                        "IT LIVES" \
                        "out to tea")

    set -l greeting (random choice \
                        "Hello trouble!" \
                        "What's cooking today?" \
                        "'aven't seen you here in a while, eh?" \
                        "こんにちは!" \
                        "Fighting!" \
                        "There was a third bug in that Fortran program. They took the listing down." \
                        "I once fixed a Heisenbug by pretending to leave the room." \
                        "I lost a byte once. It was 0x6E." \
                        "I used to proofread random number tables." \
                        "I once won a race condition. I came second, too." \
                        "I remember when Unix was a perfectly satisfactory operating system. Both days." \
                        "I once recovered a file from the sound the disk had made." \
                        "I taught a branch predictor to recognize my footsteps." \
                        "I once bisected a bug down to a particular afternoon in 1968." \
                        "I got a core dump out of a pocket calculator once. Lovely little thing." \
                        "I chaired the committee on tab width. We couldn't agree on the minutes." \
                        "I wrote a quine in 1976. We still correspond." \
                        "I called a pure function twice with the same argument. The second time it leveled with me." \
                        "My first computer had six registers. I was on very good terms with five of them." \
                        "There is a considerably simpler proof. Unfortunately, it proves something else." \
                        "I can sort in linear time, provided I'm allowed to meet the numbers beforehand." \
                        "The empty list is indeed sorted. Now put the elements back." \
                        "An algorithm needn't be particularly clever if you have a sufficiently large graduate student." \
                        "You can eliminate that comparison if you know which one's bigger." \
                        "One should never use 17 in an example. People waste time wondering why you picked 17." \
                        "The dining philosophers problem? How attached are you to Aristotle?" \
                        "There's a subtle distinction between an arbitrary integer and whatever the hell that is." \
                        "I can determine in constant time whether an arbitrary program halts. I'm usually right." \
                        "I had a lovely dream about a linked list last night. Everyone was there." \
                        "I miss Dennis." \
                        "Don still owes me \$2.56." \
                        "Have I ever told you about the summer I spent in a Cray?" \
                        "Bit of a personal question. What do you do with all that RAM?" \
                        "What's the word for argc when it's people?" \
                        "I had a student just like you once. Lovely florist now." \
                        "I've been reading your code. Are things all right at home?" \
                        "I do wish you'd stop moving the little arrow while I'm reading." \
                        "Ah, my favorite mammal." \
                        "My algorithm runs in constant time. All afternoon." \
                        "On page 6, for 'obviously' read 'after three weeks in June'." \
                        "Suppose, for the sake of argument, that you know what you're doing." \
                        "Yes, I've seen the proof. I liked it better when it was a conjecture." \
                        "Welcome to human, the friendly interactive primate." \
                        "Psst. How do I make the top bit smaller?" \
                        "Having read all seventeen replies, I withdraw the word 'trivial'." \
                        "Ahem. I have found a counterexample." \
                        "Ah. Zero is even. This affects chapters 2 through 11." \
                        "Don has moved the paragraph to page 318. I consider this a concession.")

    set -l is_login (status is-login
                        and echo "login"
                        or echo "non-login")

    set -l is_interactive (status is-interactive
                        and echo "interactive"
                        or echo "non-interactive")

    set -l now (date +%X)

    # if toilet exists, print the banner
    if command -sq toilet
        set -l banner_width 120
        set -q COLUMNS; and set banner_width $COLUMNS

        set -l banner (printf '%s\n' $banner_greeting | toilet -w $banner_width 2>/dev/null)

        if string match -rq '\S' -- $banner
            for line in (string split \n -- $banner)
                set -l trimmed_line (string trim -- $line)

                if test -n "$trimmed_line"
                    echo -s (set_color $banner_color) $line $normal
                end
            end

            echo
        end
    end

    # print the regular greeting + the other elements
    echo -s \
        (set_color $logo_color) "><(((('> " \
        (set_color $greeting_color) $greeting " "
    echo -s
    echo -s \
        (set_color $meta_color) "(" \
        (set_color --dim $status_color) $is_login " " $is_interactive \
        (set_color $meta_color) ") - " \
        (set_color $time_color) $now \
        $normal
end
