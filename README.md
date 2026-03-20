# SSHD 접근 제한 (firewalld)

SSH 무차별 대입 공격(brute force) 대응을 위해 허용된 IP 대역만 SSH 접속을 허용하도록 firewalld를 구성한다.

## 배경

- Rocky Linux 8 이상에서는 TCP Wrappers(`hosts.allow`/`hosts.deny`)가 제거되어 사용 불가
- OpenSSH 8.0은 `libwrap` 없이 빌드되어 있음
- 대안으로 **firewalld rich rules**을 사용하여 IP 기반 접근 제어 수행

## 허용 대역

| 대역 | 설명 |
|------|------|
| `192.168.0.0/16` | 사설 IP 전체 |
| `175.207.29.0/24` | 공인 IP C클래스 |
| `211.34.60.0/24` | 공인 IP C클래스 |

위 대역 외의 모든 IP에서 SSH(22번 포트) 접근이 차단된다.

## 스크립트 사용법

```bash
# SSH 접근 제한 적용
./sshd-allow.sh apply

# 현재 설정 확인
./sshd-allow.sh status

# 원래 설정으로 복원 (모든 IP 허용)
./sshd-allow.sh rollback
```

## 수동 관리

### IP 대역 추가
```bash
firewall-cmd --permanent --zone=public \
  --add-rich-rule='rule family="ipv4" source address="추가할IP/대역" service name="ssh" accept'
firewall-cmd --reload
```

### IP 대역 제거
```bash
firewall-cmd --permanent --zone=public \
  --remove-rich-rule='rule family="ipv4" source address="제거할IP/대역" service name="ssh" accept'
firewall-cmd --reload
```

### 현재 규칙 확인
```bash
firewall-cmd --zone=public --list-rich-rules
```

## 적용 원리

1. 허용 대역에 대해 `rich rule`로 SSH accept 규칙을 추가
2. 기본 `ssh` 서비스를 zone에서 제거하여 전체 허용을 차단
3. `--permanent` 옵션으로 재부팅 후에도 설정 유지

## 롤백

설정 문제 발생 시 `./sshd-allow.sh rollback` 실행 또는 수동으로:

```bash
firewall-cmd --permanent --zone=public --add-service=ssh
firewall-cmd --permanent --zone=public --remove-rich-rule='rule family="ipv4" source address="192.168.0.0/16" service name="ssh" accept'
firewall-cmd --permanent --zone=public --remove-rich-rule='rule family="ipv4" source address="175.207.29.0/24" service name="ssh" accept'
firewall-cmd --permanent --zone=public --remove-rich-rule='rule family="ipv4" source address="211.34.60.0/24" service name="ssh" accept'
firewall-cmd --reload
```

## 로그

적용/롤백 이력은 `/var/log/sshd-allow.log`에 기록된다.
