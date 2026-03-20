#!/bin/bash
#===============================================================================
# sshd-allow.sh - SSH 접근을 허용된 IP 대역만으로 제한하는 스크립트
#
# 허용 대역:
#   192.168.0.0/16    - 사설 IP 전체
#   175.207.29.0/24   - 공인 IP C클래스
#   211.34.60.0/24    - 공인 IP C클래스
#
# 방식: firewalld rich rule 사용
#===============================================================================

set -euo pipefail

# --- 설정 ---
ALLOWED_NETWORKS=(
    "192.168.0.0/16"
    "175.207.29.0/24"
    "211.34.60.0/24"
)

ZONE="public"
LOG_FILE="/var/log/sshd-allow.log"

# --- 함수 ---
log() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "$msg"
    echo "$msg" >> "$LOG_FILE"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "ERROR: root 권한으로 실행하세요." >&2
        exit 1
    fi
}

check_firewalld() {
    if ! systemctl is-active --quiet firewalld; then
        echo "ERROR: firewalld가 실행 중이 아닙니다." >&2
        exit 1
    fi
}

show_current_config() {
    echo "============================================"
    echo " 현재 firewalld SSH 설정"
    echo "============================================"
    echo ""
    echo "[존: ${ZONE}]"
    firewall-cmd --zone="${ZONE}" --list-services
    echo ""
    echo "[SSH 관련 rich rules]"
    firewall-cmd --zone="${ZONE}" --list-rich-rules 2>/dev/null | grep -i ssh || echo "(없음)"
    echo ""
}

apply_rules() {
    log "===== SSH 접근 제한 설정 시작 ====="

    # 1) 허용 IP 대역에 대한 rich rule 추가
    for net in "${ALLOWED_NETWORKS[@]}"; do
        log "허용 추가: ${net}"
        firewall-cmd --permanent --zone="${ZONE}" \
            --add-rich-rule="rule family=\"ipv4\" source address=\"${net}\" service name=\"ssh\" accept"
    done

    # 2) 기본 ssh 서비스 제거 (모든 IP 허용 -> 차단)
    if firewall-cmd --zone="${ZONE}" --query-service=ssh 2>/dev/null; then
        log "기본 ssh 서비스 제거 (전체 허용 -> 차단)"
        firewall-cmd --permanent --zone="${ZONE}" --remove-service=ssh
    fi

    # 3) 방화벽 리로드
    log "firewalld 리로드"
    firewall-cmd --reload

    log "===== 설정 완료 ====="
}

verify_rules() {
    echo ""
    echo "============================================"
    echo " 적용 결과 확인"
    echo "============================================"
    echo ""
    echo "[존: ${ZONE}] 서비스 목록:"
    firewall-cmd --zone="${ZONE}" --list-services
    echo ""
    echo "[SSH 관련 rich rules]:"
    firewall-cmd --zone="${ZONE}" --list-rich-rules | grep -i ssh || echo "(없음)"
    echo ""

    # 허용 대역 요약
    echo "[허용된 SSH 접근 대역]:"
    for net in "${ALLOWED_NETWORKS[@]}"; do
        echo "  - ${net}"
    done
    echo ""
    echo "위 대역 외의 모든 IP에서 SSH 접근이 차단됩니다."
}

rollback() {
    log "===== 롤백 시작 ====="

    # rich rule 제거
    for net in "${ALLOWED_NETWORKS[@]}"; do
        log "rich rule 제거: ${net}"
        firewall-cmd --permanent --zone="${ZONE}" \
            --remove-rich-rule="rule family=\"ipv4\" source address=\"${net}\" service name=\"ssh\" accept" 2>/dev/null || true
    done

    # 기본 ssh 서비스 복원
    log "기본 ssh 서비스 복원"
    firewall-cmd --permanent --zone="${ZONE}" --add-service=ssh

    firewall-cmd --reload
    log "===== 롤백 완료 - 모든 IP에서 SSH 접근 가능 ====="
}

usage() {
    cat <<USAGE
사용법: $0 {apply|rollback|status}

  apply    - SSH 접근을 허용된 IP 대역만으로 제한
  rollback - 원래 설정으로 복원 (모든 IP 허용)
  status   - 현재 설정 확인

USAGE
}

# --- 메인 ---
check_root
check_firewalld

case "${1:-}" in
    apply)
        show_current_config
        echo "위 설정을 변경하여 SSH 접근을 제한합니다."
        echo "허용 대역: ${ALLOWED_NETWORKS[*]}"
        echo ""
        read -rp "계속 진행하시겠습니까? (y/N): " confirm
        if [[ "${confirm}" =~ ^[Yy]$ ]]; then
            apply_rules
            verify_rules
        else
            echo "취소되었습니다."
            exit 0
        fi
        ;;
    rollback)
        echo "SSH 접근 제한을 해제하고 원래 설정으로 복원합니다."
        read -rp "계속 진행하시겠습니까? (y/N): " confirm
        if [[ "${confirm}" =~ ^[Yy]$ ]]; then
            rollback
            show_current_config
        else
            echo "취소되었습니다."
            exit 0
        fi
        ;;
    status)
        show_current_config
        ;;
    *)
        usage
        exit 1
        ;;
esac
