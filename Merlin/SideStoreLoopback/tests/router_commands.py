"""测试专用的路由器命令替身，仅修改临时 JSON 文件"""

import ipaddress
import json
import os
from pathlib import Path
import sys

path = Path(os.environ["SIM_STATE"])
state = json.loads(path.read_text())
command, *args = sys.argv[1:]
code = 0
output = ""

if command == "iptables":
    assert args[0] == "-t"
    table = state["tables"][args[1]]
    operation, chain, *rule = args[2:]
    if operation == "-N":
        if chain in table:
            code = 1
        else:
            table[chain] = []
    elif chain not in table:
        code = 1
    elif operation == "-S":
        output = "\n".join("-A " + chain + " " + " ".join(row) for row in table[chain])
    elif operation == "-C":
        code = 0 if rule in table[chain] else 1
    elif operation == "-A":
        table[chain].append(rule)
    elif operation == "-I":
        table[chain].insert(int(rule[0]) - 1, rule[1:])
    elif operation == "-D":
        if rule in table[chain]:
            table[chain].remove(rule)
        else:
            code = 1
    elif operation == "-F":
        table[chain] = []
    elif operation == "-X":
        assert not table[chain]
        del table[chain]
    else:
        raise AssertionError(args)
elif command == "ip":
    if args[:2] == ["rule", "show"]:
        output = "\n".join(f"{pref}: from all {row}" for pref, rows in sorted(state["rules"].items(), key=lambda pair: int(pair[0])) for row in (rows if isinstance(rows, list) else [rows]))
    elif args[0] == "rule":
        fields = dict(zip(args[2::2], args[3::2]))
        pref = fields["pref"]
        network = ipaddress.ip_network(fields["to"], strict=False)
        destination = str(network.network_address) if network.prefixlen == 32 else str(network)
        row = f'to {destination} iif {fields["iif"]} lookup {fields["lookup"]}'
        if args[1] == "add":
            previous = state["rules"].get(pref)
            if previous is None:
                state["rules"][pref] = row
            else:
                state["rules"][pref] = (previous if isinstance(previous, list) else [previous]) + [row]
        else:
            previous = state["rules"].get(pref)
            rows = previous if isinstance(previous, list) else [previous]
            if row not in rows:
                code = 1
            else:
                rows.remove(row)
                if not rows:
                    del state["rules"][pref]
                else:
                    state["rules"][pref] = rows[0] if len(rows) == 1 else rows
    elif args[:2] == ["route", "replace"]:
        assert args[3] == "dev" and args[5] == "table"
        state["routes"][args[6]] = f"{args[2]} dev {args[4]}"
    elif args[:2] == ["route", "del"]:
        expected = f"{args[2]} dev {args[4]}"
        if state["routes"].get(args[6]) == expected:
            del state["routes"][args[6]]
        else:
            code = 1
    else:
        raise AssertionError(args)
elif command == "dbus":
    values = state["dbus"]
    operation, value = args
    if operation == "get":
        output = values.get(value, "")
    elif operation == "set":
        key, content = value.split("=", 1)
        values[key] = content
    elif operation == "remove":
        values.pop(value, None)
    elif operation == "list":
        output = "\n".join(f"{key}={content}" for key, content in values.items() if key.startswith(value))
    else:
        raise AssertionError(args)
else:
    raise AssertionError(command)

path.write_text(json.dumps(state))
if output:
    print(output)
sys.exit(code)
