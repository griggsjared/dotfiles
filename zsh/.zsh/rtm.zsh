# Rex session picker from the shell, like tm

# rtm            opens the pick_session picker on the Rex client that shows this terminal
# rtm NAME       goes straight to the session NAME or its alias names, or opens the picker
# rtm ls         lists the running sessions, most recently used first
# With several clients connected, a bare `rex do` cannot tell which one you mean.
rtm() {
  if [[ -z "$REX_BLOCK" ]]; then
    echo "rtm: run this inside a Rex terminal"
    return 1
  fi

  if [[ "$1" == "ls" ]]; then
    rex session ls
    return
  fi

  local client
  client=$(rex block inspect "$REX_BLOCK" --json | jq -r '.block.owner // empty')

  local -a args=(do pick_session)
  [[ -n "$1" ]] && args+=("name=$1")

  if [[ -n "$client" ]]; then
    rex -C "$client" "${args[@]}" "client_id=$client"
  else
    rex "${args[@]}"
  fi
}
