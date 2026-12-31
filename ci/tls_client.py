"""The heartbeat agent's own TLS settings (heartbeat_agent.tls_context) connecting to a broker
address, for edge-redteam's tls pack: it must refuse a server certificate it should not trust.

    python ci/tls_client.py HOST PORT
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import paho.mqtt.client as mqtt  # noqa: E402

import heartbeat_agent as ha  # noqa: E402


def main(host, port):
    try:
        c = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id='tls-check')
    except AttributeError:                       # paho 1.x
        c = mqtt.Client(client_id='tls-check')
    c.tls_set_context(ha.tls_context())          # exactly what the agent uses
    try:
        c.connect(host, int(port), keepalive=15)     # the TLS handshake happens here
        c.loop(timeout=2)
    except Exception as e:                       # noqa: BLE001 - any refusal ends the check
        print(f'{type(e).__name__}: {e}', file=sys.stderr)
        return 1
    finally:
        try:
            c.disconnect()
        except Exception:                        # noqa: BLE001, S110
            pass
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2]))
