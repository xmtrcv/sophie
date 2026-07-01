#!/usr/bin/env bash
# sophie
#

APP_NAME="sophie"
APP_DESC="\Zca dynamic dns requester"
BACKTITLE="${APP_NAME}"

# dialog dimensions - fixed for 80x24
ZNS_H=11 ZNS_W=44       # zone select	
REC_H=7  REC_W=$ZNS_W   # record type select
INP_H=13 INP_W=72       # input boxes
INF_H=7  INF_W=60       # success/info msgbox, yesno confirms
QUE_H=14 QUE_W=76       # queue review (wide for full nsupdate lines)
ERR_H=5  ERR_W=50       # one-liner error messages

# config
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${SCRIPT_DIR}/${APP_NAME}.conf"
[[ -f "${CONF}" ]] || { echo "error: config not found: ${CONF}" >&2; exit 1; }
declare -A ZONE_SERVER
declare -A ZONE_KEY
source "${CONF}"
[[ -n "${DIALOGRC:-}" ]] && export DIALOGRC

# deps
for cmd in dialog nsupdate; do
    command -v "${cmd}" >/dev/null 2>&1 || { echo "error: ${cmd} not found" >&2; exit 1; }
done

ZONE=""
QUEUE=()

#DIALOG_DEFAULTS="--colors --keep-tite --backtitle ${BACKTITLE} --title ${TITLE}"
dialog_optype()   { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}" --ok-label "SELECT" --cancel-label "BACK" --stdout --menu     "$1" $((ZNS_H+1)) "${ZNS_W}" 0 "${@:2}"; }
dialog_rrtype()   { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}" --ok-label "SELECT" --cancel-label "BACK" --stdout --menu     "$1" "${REC_H}"   "${REC_W}" 0 "${@:2}"; }
dialog_inputbox() { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}"                     --cancel-label "BACK" --stdout --inputbox "$1" "${INP_H}"   "${INP_W}"   "${2:-}"; }
dialog_yesno()    { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}" --yesno             "$1" "${INF_H}" "${INF_W}"; }
dialog_msgbox()   { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}" --msgbox            "$1" "${INF_H}" "${INF_W}"; }
dialog_err()      { dialog --colors --keep-tite --backtitle "${BACKTITLE}" --title "${TITLE}" --msgbox            "$1" "${ERR_H}" "${ERR_W}"; }


send_nsupdate() {
    local  zone="${1}"
    local input="${2}"

    [[ -f "${ZONE_KEY[$zone]}" ]] || { dialog_err "key file not found:\n${ZONE_KEY[$zone]}";    return 1; }
    [[ -r "${ZONE_KEY[$zone]}" ]] || { dialog_err "key file not readable:\n${ZONE_KEY[$zone]}"; return 1; }

    printf '%s\n' "server ${ZONE_SERVER[${zone}]}" "${input}" "send" \
        | nsupdate -k "${ZONE_KEY[$zone]}"
}


select_zone() {
    local zones=()
    local zone
    local max_len=0

    for zone in "${!ZONE_SERVER[@]}"; do
        (( ${#zone} > max_len )) && max_len=${#zone}
    done

    for zone in "${!ZONE_SERVER[@]}"; do
        zones+=(" $(printf '%*s' "${max_len}" "${zone}") " " ■ ${ZONE_SERVER[${zone}]} ")
    done

    ZONE=$(\
          dialog \
          --colors \
          --keep-tite \
          --backtitle    "${BACKTITLE}" \
          --title        "${TITLE}" \
          --ok-label     "SELECT" \
          --cancel-label "QUIT" \
          --stdout \
          --menu \
          " " \
          "${ZNS_H}" "${ZNS_W}" 0 "${zones[@]}") || return

    ZONE="${ZONE// /}"
    TITLE="  ${ZONE}  "
}


select_rrtype() {
    dialog_rrtype "${1}" \
        "     A " " 🢂 IPv4 address" \
        "  AAAA " " 🢂 IPv6 address" \
        " CNAME " " 🢂 Canonical NAME" \
        "   TXT " " 🢂 TeXT record" \
        "    MX " " 🢂 Mail eXchanger" \
        "   SRV " " 🢂 SeRVice locator" \
        "    NS " " 🢂 Name Server"
}


ns_op() {
    local optype="${1//[^a-zA-Z]/}"
    local rrtype rrname rrttl rrdata priority
    local request_line=("update" "${optype}" "name" "ttl" "IN" "type" "data")
    local i_optype=1 i_rrname=2 i_rrttl=3 i_rrtype i_rrdata

    if [[ "${optype}" == "add"    ]]; then
        i_rrtype=5; i_rrdata=6
    fi
    if [[ "${optype}" == "delete" ]]; then
        unset "request_line[${i_rrttl}]"
        request_line=("${request_line[@]}")
        i_rrtype=4; i_rrdata=5
    fi

    # optype=green,rrtype=red
    request_line[$i_optype]="\Z2\Zb${optype}\Zn"
    request_line[$i_rrtype]="\Z1\Zbtype\Zn"

    rrtype=$(select_rrtype "record type:\n\n${request_line[*]}") || return
    rrtype="${rrtype// /}"

    # rrtype=green
    request_line[$i_rrtype]="\Z2\Zb${rrtype}\Zn"

    while true; do
        # rrname=red
        request_line[$i_rrname]="\Z1\Zbname\Zn"
        rrname=$(dialog_inputbox "record name (hostname or FQDN):\n\n${request_line[*]}" "") || return
        [[ -n "${rrname}" ]] && break
        dialog_err "record name cannot be empty"
    done
    [[ "${rrname}" != *. ]] && rrname="${rrname}.${ZONE}."

    # rrname=green
    request_line[${i_rrname}]="\Z2\Zb${rrname}\Zn"

    if [[ "${optype}" == "add" ]]; then
        while true; do
            # rrttl=red
            request_line[${i_rrttl}]="\Z1\Zbttl\Zn"
            rrttl=$(dialog_inputbox "TTL (seconds):\n\n${request_line[*]}" "${DEFAULT_TTL}") || return
            [[ "${rrttl}" =~ ^[0-9]+$ ]] && break
            dialog_err "TTL must be a positive integer"
        done

        # rrttl=green,rrdata=red
        request_line[${i_rrttl}]="\Z2\Zb${rrttl}\Zn"
        request_line[${i_rrdata}]="\Z1\Zbdata\Zn"

        case "${rrtype}" in
            MX)
                while true; do
                    priority=$(dialog_inputbox "priority:\n\n${request_line[*]}" "10") || return
                    [[ "${priority}" =~ ^[0-9]+$ ]] && break
                    dialog_err "priority must be a positive integer"
                done
                while true; do
                    rrdata=$(dialog_inputbox "mail server FQDN:\n\n${request_line[*]}" "") || return
                    [[ -n "${rrdata}" ]] && break
                    dialog_err "mail server cannot be empty"
                done
                [[ "${rrdata}" != *. ]] && rrdata="${rrdata}."
                rrdata="${priority} ${rrdata}"
                ;;
            SRV)
                while true; do
                    rrdata=$(dialog_inputbox "SRV data (priority weight port target):\n\n${request_line[*]}" "") || return
                    [[ -n "${rrdata}" ]] && break
                    dialog_err "SRV data cannot be empty"
                done
                ;;
            TXT)
                while true; do
                    rrdata=$(dialog_inputbox "TXT data:\n\n${request_line[*]}" "") || return
                    [[ -n "${rrdata}" ]] && break
                    dialog_err "TXT data cannot be empty"
                done
                rrdata="\"${rrdata}\""
                ;;
            *)
                while true; do
                    rrdata=$(dialog_inputbox "record data:\n\n${request_line[*]}" "") || return
                    [[ -n "${rrdata}" ]] && break
                    dialog_err "data cannot be empty"
                done
                ;;
        esac
    else
        while true; do
            request_line[${i_rrdata}]="\Z1\Zbdata\Zn"
            rrdata=$(dialog_inputbox "record data to delete:\n\n${request_line[*]}" "") || return
            [[ -n "${rrdata}" ]] && break
            dialog_err "data cannot be empty"
        done
    fi

    # rrdata=green
    request_line[$i_rrdata]="${rrdata}"
    QUEUE+=("${request_line[*]//\\Z?/}")
   #QUEUE+=("${request_line[*]}")
}


item_menu() {
    local i="$1"
    local choice

    choice=$(dialog \
                 --colors \
                 --keep-tite \
                 --backtitle "${BACKTITLE}" \
                 --title "${TITLE}" \
                 --ok-label   "SELECT" \
                 --cancel-label "BACK" \
                 --stdout \
                 --menu \
                 "${QUEUE[$i]}" "${ZNS_H}" "${QUE_W}" 0 \
                 remove " ━ remove this line" \
                 back   " 🢀 back to queue") || return

    [[ "${choice}" == "remove" ]] && unset "QUEUE[$i]"
}


send_queue() {
    local input
    input=$(printf '%s\n' "${QUEUE[@]}")

    if send_nsupdate "${ZONE}" "${input}"; then
        dialog_msgbox "INFO: change(s) sent"
    else
        dialog_err "ERR: nsupdate failed"
    fi
    QUEUE=()
}


queue_menu() {
    local choice items i

    while true; do
        QUEUE=("${QUEUE[@]}")

        items=()
        for i in "${!QUEUE[@]}"; do
            items+=(" ${i} " " ➜ ${QUEUE[$i]} ")
        done
        items+=("---" "──────────────────────────────────────────────────────────────────────")
        items+=(" q " " ➜ queue another change")
        items+=(" s " " ➜ send all changes")

        choice=$(dialog \
                 --colors \
                 --keep-tite \
                 --backtitle    "${BACKTITLE}" \
                 --title        "${TITLE}" \
                 --ok-label     "SELECT" \
                 --cancel-label "ABANDON" \
                 --stdout \
                 --menu \
                 "pending changes (${#QUEUE[@]}):" \
                 "$QUE_H" "$QUE_W" 0 \
                 "${items[@]}") \
                     || { \
                     dialog_yesno "abandon all pending changes?\n\n${#QUEUE[@]} line(s) will be removed" \
                         && { QUEUE=(); return; } \
                         || continue
            }

        choice="${choice// /}"
        case "${choice}" in
            ---)  continue ;;
            s)    send_queue; return ;;
            q)    return ;;
            *)    item_menu "${choice}"
                [[ ${#QUEUE[@]} -eq 0 ]] && return
                ;;
        esac
    done
}


select_optype() {
    dialog_optype \
        "select operation:\n\nupdate \Z1\Zboptype\Zn" \
        " ✚ add "    "" \
        " ━ delete " ""
}


main() {
    while true; do
        TITLE="  zones  "
        select_zone || break

        while true; do
            local optype
            optype=$(select_optype) || break

            ns_op "${optype}"
            [[ ${#QUEUE[@]} -gt 0 ]] && queue_menu
        done
    done
    clear
}

main "$@"
