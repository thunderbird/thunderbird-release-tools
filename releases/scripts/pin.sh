#!/bin/bash

set -e


# Include shared functions
. "$(dirname "$0")/.shared.sh"


usage() {
    printf "\e[1;97musage:\033[0m $(basename "$0") [--help/-h|--tip/-t|--default/-d]\n"
    printf "pins checkout to the latest Firefox release tag for the current branch\n"
    printf "pass -t to pin to current tip revision\n"
    printf "pass -d to pin to default tip (no revision)\n\n"

    printf "\e[92m100%% organic\e[0m\n"
    printf "\e[32mmade without ai\e[0m\n"
}

nothing_to_commit() {
    if [[ $(git status) == *"nothing to commit"* ]]; then
        true
    else
        false
    fi
}

enable_gecko_rev() {
    # Uncomment GECKO_HEAD_REV on disk
    sed -i -e "0,/^[[:space:]]*$/{s/^#[[:space:]]*GECKO_HEAD_REV:/GECKO_HEAD_REV:/}" "$gecko_rev_yml"
}

disable_gecko_rev() {
    # Comment out GECKO_HEAD_REV on disk
    sed -i -e "0,/^[[:space:]]*$/{s/^[[:space:]]*GECKO_HEAD_REV:/# GECKO_HEAD_REV:/}" "$gecko_rev_yml"
}


# Parse arguments
declare -A valid_args=(
    [help]='h help'
    [tip]='t tip'
    [default]='d default'
)
parse_args valid_args[@] 0 "$@"


# Verify requirements
verify_git_repo
verify_comm_checkout


if opt_passed "${valid_args[help]}"; then
    usage
    exit 0
fi


# Get currently active branch
branch="$(git branch --show-current)"


# Get paths to version files and .gecko_rev.yml
git_root="$(git rev-parse --show-toplevel)"

ver_txt="$git_root/mail/config/version.txt"
ver_disp_txt="$git_root/mail/config/version_display.txt"
gecko_rev_yml="$git_root/.gecko_rev.yml"


# Get current version numbers
ver="$(cat "$ver_txt")"
ver_disp="$(cat "$ver_disp_txt")"


# Get components of version number
IFS='.' read -r major minor patch < "$ver_txt"


# Construct base tag and release tag regex
ver_re="${major}_([0-9]+_[0-9]+|[0-9]+)"

case $branch in
    beta)
        ver_re="${ver_re}b[0-9]*"
        ;;

    esr*)
        ver_re="${ver_re}esr"
        ;;
esac

base_tag="FIREFOX_RELEASE_${major}_BASE"
rel_tag_re="FIREFOX_${ver_re}_(RELEASE|BUILD[0-9]+)"


# If pinning to tip
if opt_passed "${valid_args[tip]}" || opt_passed "${valid_args[default]}"; then
    # Set pin tag to default
    pin_tag="default"

    # If pinning to default tip
    if opt_passed "${valid_args[default]}"; then
        # Echo pinning message
        echo_info "pinning to default tip"
    
        disable_gecko_rev
    else
        # Echo pinning message
        echo_info "pinning to tip revision"

        # GECKO_HEAD_REF can stay "default", because GECKO_HEAD_REV overrides it
        enable_gecko_rev


        # Enter Firefox directory
        cd ..

        # Retrieve Mercurial revision associated with Firefox tip revision
        git_wrap fetch origin "$branch"
        pin_rev=$(git2hg firefox $(git rev-parse $branch))

        # Return to Thunderbird directory
        cd "$git_root"
    fi
else
    # Ensure that GECKO_HEAD_REV is not commented out
    if ! grep -qG "^[[:space:]]*GECKO_HEAD_REV:" "$gecko_rev_yml"; then
        enable_gecko_rev
    fi


    # Enter Firefox directory
    cd ..

    # Get tag to pin
    git_wrap fetch origin "$branch"
    tags=(
        $(git for-each-ref --sort=creatordate --format '%(refname)' refs/tags |
        grep -oE "($base_tag|$rel_tag_re)")
    )

    if [ -z "${#tags[@]}" ]; then
        echo_err "no viable tags found"
        exit -1;
    fi

    idx=$((${#tags[@]} - 1))  # Index of last tag in array
    pin_tag="${tags[$idx]}"

    # Retrieve Mercurial revision associated with selected tag
    pin_rev=$(git2hg firefox $(git rev-list -n 1 $pin_tag))


    # Return to Thunderbird directory
    cd "$git_root"


    # Echo pinning message
    echo_info "pinning tag $pin_tag"
fi

# Write pin tag to disk
sed -i -e "s/^GECKO_HEAD_REF:.*$/GECKO_HEAD_REF: $pin_tag/" "$gecko_rev_yml"

# If there is a revision to pin, write revision to disk
if [ -n "$pin_rev" ]; then
    echo_info "pinning revision $pin_rev"
    sed -i -e "s/^GECKO_HEAD_REV:.*$/GECKO_HEAD_REV: $pin_rev/" "$gecko_rev_yml"
fi


if nothing_to_commit; then
    if opt_passed "${valid_args[tip]}"; then
        echo_info "you are already pinned to default tip"
    elif opt_passed "${valid_args[default]}"; then
        echo_info "you are already pinned to tip revision"
    else
        echo_info "you are already pinned to the latest tag"
    fi
else
    # Commit pin
    commit_msg="No bug - Pin to mozilla-$branch"
    if opt_passed "${valid_args[tip]}"; then
        commit_msg="$commit_msg tip (${pin_tag})."
    elif opt_passed "${valid_args[tip]}"; then
        commit_msg="$commit_msg tip (${pin_tag}/${pin_rev:0:12})."
    else
        commit_msg="$commit_msg (${pin_tag}/${pin_rev:0:12})."
    fi
    commit_msg="$commit_msg r+a=release"

    git_wrap add "$gecko_rev_yml"
    git_wrap commit -q -m "$commit_msg"

    if [ $? -ne 0 ]; then
        echo_err "an unexpected error occurred"
        exit -1
    fi


    # Output diff
    git_wrap diff --color HEAD~1 HEAD


    # Success
    party_print "pinning successful!"
fi
