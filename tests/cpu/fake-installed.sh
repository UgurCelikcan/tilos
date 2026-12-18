#!/usr/bin/env bash
# Test kancası: TILOS_INSTALLED_CMD olarak kullanılır. Paket, TILOS_FAKE_INSTALLED boşluklu listesindeyse çıkış 0.
case " ${TILOS_FAKE_INSTALLED:-} " in
    *" $1 "*) exit 0 ;;
esac
exit 1
