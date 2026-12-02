#!/usr/bin/env python3
"""Offline validation for the DevOps assignment.

Runs without network or AWS credentials. Checks:
  1. HCL syntax sanity (balanced braces/brackets/parens/quotes) for every .tf file
  2. terraform-fmt style "=" alignment inside attribute groups
  3. Every JSON file parses; IAM policy shape is valid
  4. Every ci role template renders to exactly the committed example JSON
  5. Task-specific requirements (5 VMs, distinct settings, provisioned-IOPS
     disk, prevent_destroy + lock, azurerm backend, RBAC structure, Task 5 fixes)
If the terraform binary is on PATH it also runs fmt -check, init -backend=false
and validate for every root module.
"""
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOTS = ["Task2-bootstrap-state", "Task1+2-vm-fleet", "Task3-identity-cross-subscription", "Task5-bugfix/aws", "Task5-bugfix/azure"]
failures, passes = [], []


def check(cond, msg):
    (passes if cond else failures).append(msg)


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as fh:
        return fh.read()


def tf_files():
    for dp, dn, fn in os.walk(ROOT):
        dn[:] = [d for d in dn if not d.startswith(".")]
        for f in fn:
            if f.endswith(".tf"):
                yield os.path.relpath(os.path.join(dp, f), ROOT)


# ---------------------------------------------------------------- 1. syntax
def hcl_balanced(text):
    stack, i, n = [], 0, len(text)
    pairs = {"}": "{", "]": "[", ")": "("}
    while i < n:
        c = text[i]
        if c == "#" or text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            if j < 0:
                return "unterminated block comment"
            i = j + 2
            continue
        if c == '"':
            i += 1
            depth = 0
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text.startswith("${", i):
                    depth += 1
                    i += 2
                    continue
                if text[i] == "}" and depth:
                    depth -= 1
                elif text[i] == '"' and depth == 0:
                    break
                elif text[i] == "\n" and depth == 0:
                    return "unterminated string near offset %d" % i
                i += 1
            i += 1
            continue
        if c in "{[(":
            stack.append(c)
        elif c in "}])":
            if not stack or stack.pop() != pairs[c]:
                return "unbalanced %r at offset %d" % (c, i)
        i += 1
    return "unclosed %s" % "".join(stack) if stack else None


# ------------------------------------------------------- 2. fmt alignment
ATTR = re.compile(r"^(\s*)([A-Za-z_][\w-]*)(\s*)=(?!=)\s*(.*)$")


def opens_multiline(value):
    v = value.split("#")[0].rstrip()
    depth = 0
    for ch in v:
        if ch in "{[(":
            depth += 1
        elif ch in "}])":
            depth -= 1
    return depth > 0 or v.endswith("<<EOF")


def fmt_alignment_errors(text):
    errs, group = [], []
    lines = text.split("\n")

    def flush():
        if len(group) > 1:
            width = max(len(k) for _, _, k, _ in group)
            for ln, ind, key, sp in group:
                if len(key) + len(sp) != width + 1:
                    errs.append("line %d: '%s' not aligned" % (ln, key))
        elif len(group) == 1:
            ln, ind, key, sp = group[0]
            if sp != " ":
                errs.append("line %d: '%s' should have one space before '='" % (ln, key))
        group.clear()

    depth_skip = 0
    for idx, line in enumerate(lines, 1):
        m = ATTR.match(line)
        if m and not line.strip().startswith("#"):
            ind, key, sp, val = m.groups()
            if opens_multiline(val):
                flush()
                if sp != " ":
                    errs.append("line %d: '%s' should have one space before '='" % (idx, key))
                continue
            if group and group[0][1] != ind:
                flush()
            group.append((idx, ind, key, sp))
        else:
            flush()
    flush()
    return errs


for f in sorted(tf_files()):
    text = read(f)
    err = hcl_balanced(text)
    check(err is None, "syntax balanced: %s%s" % (f, "" if err is None else " -> " + err))
    al = fmt_alignment_errors(text)
    check(not al, "fmt alignment: %s%s" % (f, "" if not al else " -> " + "; ".join(al)))
    check(text.endswith("\n") and not text.endswith("\n\n"), "single trailing newline: %s" % f)
    check("\t" not in text, "no tabs: %s" % f)

# -------------------------------------------------------------- 3. JSON
for dp, dn, fn in os.walk(ROOT):
    dn[:] = [d for d in dn if not d.startswith(".")]
    for f in fn:
        if f.endswith(".json"):
            rel = os.path.relpath(os.path.join(dp, f), ROOT)
            try:
                json.loads(read(rel))
                check(True, "valid JSON: %s" % rel)
            except ValueError as exc:
                check(False, "valid JSON: %s -> %s" % (rel, exc))


def valid_role(doc):
    for k in ("Name", "IsCustom", "Description", "Actions", "NotActions", "DataActions", "NotDataActions", "AssignableScopes"):
        if k not in doc:
            return "missing %s" % k
    if not (doc["Actions"] or doc["DataActions"]):
        return "grants nothing"
    for s in doc["AssignableScopes"]:
        if not re.fullmatch(r"/subscriptions/[0-9a-f-]{36}(/resourceGroups/[\w.-]+)?", s):
            return "bad assignable scope %s" % s
    return None


# ------------------------------------------------- 4. template render
EXAMPLE = dict(subscription_id="00000000-0000-0000-0000-000000000000", app_resource_group="rg-app")
ROLE_FILES = ["ci-acr-push", "ci-containerapp-deploy", "ci-artifacts-read"]
sub_a = read("Task3-identity-cross-subscription/subscription_a.tf")
ci_actions = []
for name in ROLE_FILES:
    tpl = read("Task4-policies/%s.json.tftpl" % name)
    check(set(re.findall(r"\$\{(\w+)\}", tpl)) == set(EXAMPLE), "%s: template variables match" % name)
    rendered = json.loads(re.sub(r"\$\{(\w+)\}", lambda m: EXAMPLE[m.group(1)], tpl))
    committed = json.loads(read("Task4-policies/%s.json" % name))
    check(rendered == committed, "%s: rendered template == committed JSON" % name)
    err = valid_role(committed)
    check(err is None, "%s: valid Azure custom role%s" % (name, "" if err is None else ": " + err))
    check(committed["Name"] == name, "%s: role Name matches file" % name)
    check('"%s"' % name in sub_a, "%s: used by Terraform" % name)
    ci_actions += committed["Actions"] + committed["DataActions"]
check("subscription_id    = var.subscription_a_id" in sub_a and "app_resource_group = var.ci_app_resource_group" in sub_a,
      "templatefile() passes every template variable")

# ---------------------------------------------- 5. requirement checks
strip = lambda t: re.sub(r"#.*", "", t)

# Task 1
tfvars = json.loads(read("Task1+2-vm-fleet/terraform.tfvars.json"))
inst = tfvars["instances"]
check(len(inst) == 5, "Task1: exactly 5 VMs")
for field in ("vm_size", "os_disk_type", "os_disk_size_gb", "key_name", "ssh_public_key_path"):
    check(len({str(v[field]) for v in inst.values()}) == 5, "Task1: all 5 %s values differ" % field)
OS_TYPES = {"Standard_LRS", "StandardSSD_LRS", "StandardSSD_ZRS", "Premium_LRS", "Premium_ZRS"}
for name, v in inst.items():
    check(v["os_disk_type"] in OS_TYPES, "Task1: %s OS disk type allowed for an OS disk" % name)
    check(v["os_disk_size_gb"] >= 30, "Task1: %s OS disk >= image size" % name)
    if v["os_disk_type"].startswith("Premium"):
        check(re.search(r"_[A-Z]\d*[a-z]*s[a-z]*(_v\d)?$", v["vm_size"]) is not None or v["vm_size"] == "Standard_B2s",
              "Task1: %s size supports premium storage" % name)
    t = v.get("data_disk_type")
    if t in ("PremiumV2_LRS", "UltraSSD_LRS"):
        size, iops, mbps = v["data_disk_size_gb"], v["data_disk_iops"], v["data_disk_mbps"]
        check(v.get("zone") in ("1", "2", "3"), "Task1: %s provisioned-IOPS disk is zonal" % name)
        check(3000 <= iops <= min(80000, size * 500), "Task1: %s Premium SSD v2 IOPS within limits" % name)
        check(125 <= mbps <= min(1200, iops / 4), "Task1: %s Premium SSD v2 MB/s within limits" % name)
check(any(v.get("data_disk_type") in ("PremiumV2_LRS", "UltraSSD_LRS") for v in inst.values()),
      "Task1: at least one provisioned-IOPS (io1/io2-equivalent) disk")
check(tfvars["protected_instance"] in inst, "Task1: protected_instance is one of the VMs")
for k in ("environment", "owner"):
    check(bool(tfvars.get(k)), "Task1: %s tag value set" % k)

mod = strip(read("Task1-modules/vm-fleet/main.tf"))
mod_vars = read("Task1-modules/vm-fleet/variables.tf")
mod_out = read("Task1-modules/vm-fleet/outputs.tf")
check(mod.count('resource "azurerm_linux_virtual_machine"') == 2, "Task1: VMs created with for_each from the single map")
check(len(re.findall(r'^variable "instances"', mod_vars, re.M)) == 1, "Task1: single 'instances' input variable")
prot_vm = mod.split('resource "azurerm_linux_virtual_machine" "protected"')[1].split("\nresource ")[0]
check(re.search(r"prevent_destroy\s*=\s*true", prot_vm) is not None, "Task1: prevent_destroy on the protected VM")
unprot_vm = mod.split('resource "azurerm_linux_virtual_machine" "this"')[1].split("\nresource ")[0]
check("prevent_destroy" not in unprot_vm, "Task1: unprotected VMs have no prevent_destroy")
check('lock_level = "CanNotDelete"' in mod, "Task1: Azure CanNotDelete lock on the protected VM")
for tag in ("Name", "Environment", "Owner"):
    check(re.search(r"\b%s\b\s*=" % tag, mod) is not None, "Task1: %s tag applied" % tag)
check(mod.count("tags = merge(var.tags, local.required_tags") >= 6, "Task1: tags on every VM, NIC, key and disk")
check('output "instance_ids"' in mod_out and 'output "private_ips"' in mod_out, "Task1: name->id and name->private IP outputs")
check("db-primary" in read("NOTES.md"), "Task1: NOTES.md explains the protected VM")

# Task 2
backend = read("Task1+2-vm-fleet/backend.tf")
check('backend "azurerm"' in backend, "Task2: azurerm remote backend configured")
check("use_azuread_auth     = true" in backend, "Task2: backend uses Entra ID auth (no storage keys)")
bvars = read("Task2-bootstrap-state/variables.tf")
for key in ("resource_group_name", "storage_account_name", "container_name"):
    val = re.search(r'%s\s*=\s*"([^"]+)"' % key, backend).group(1)
    check('"%s"' % val in bvars, "Task2: backend %s matches bootstrap default" % key)
check(re.fullmatch(r"[a-z0-9]{3,24}", re.search(r'storage_account_name\s*=\s*"([^"]+)"', backend).group(1)) is not None,
      "Task2: storage account name is valid")
check("lease" in backend.lower() and "lease" in read("NOTES.md"), "Task2: locking mechanism (blob lease) documented")

# Task 3
sub_b = read("Task3-identity-cross-subscription/subscription_b.tf")
iv = read("Task3-identity-cross-subscription/variables.tf")
check('display_name     = "group1"' in sub_a and 'display_name     = "group2"' in sub_a, "Task3: group1 and group2 exist")
check('["engine", "ci"]' in iv, "Task3: group1 members are engine and ci")
check(re.search(r'default\s*=\s*\["[^"]+", "[^"]+"\]', iv.split('variable "console_users"')[1]) is not None, "Task3: group2 has two named users")
check("azuread_service_principal.programmatic : sp.object_id" in sub_a, "Task3: group1 = service principals (programmatic only)")
check("client_secret" not in sub_a and "azuread_application_password" not in sub_a, "Task3: no client secrets created")
ra = sub_a.split('resource "azurerm_role_definition" "role_a"')[1].split("\nresource ")[0]
check('actions = ["*"]' in ra and '"Microsoft.Authorization/*/Write"' in ra and '"Microsoft.Authorization/*/Delete"' in ra,
      "Task3: roleA = everything except IAM (Microsoft.Authorization writes/deletes)")
check("principal_id       = azuread_group.group2.object_id" in sub_a, "Task3: roleA assigned to group2")
rb_assign = re.findall(r"principal_id\s*=\s*azurerm_user_assigned_identity\.role_b\.principal_id", sub_a + sub_b)
check(len(rb_assign) == 1 and "azurerm_user_assigned_identity.role_b.principal_id" in sub_b,
      "Task3: roleB's only role assignment is roleC in subscription B")
check('principal_id         = azuread_service_principal.programmatic["engine"].object_id' in sub_a,
      "Task3: only engine may use roleB (Managed Identity Operator on roleB)")
rc = sub_b.split('resource "azurerm_role_assignment" "role_b_gets_role_c"')[1]
check("scope              = local.shared_container_scope" in rc, "Task3: roleC assigned on the single container only")
check("/blobServices/default/containers/" in sub_b, "Task3: container scope is a container resource ID")
check(all(l.strip() == "provider = azurerm.sub_b" for l in sub_b.split("\n") if "provider =" in l), "Task3: subscription B resources use the sub_b provider")

# Task 4
check(all(not a.endswith("/*") and a != "*" for a in ci_actions), "Task4: no wildcard actions in ci roles")
check(not any("delete" in a.lower() or "listkeys" in a.lower() or "Microsoft.Authorization" in a for a in ci_actions),
      "Task4: no delete, key or authorization actions")
check(not any(a.startswith("Microsoft.Storage") and not a.endswith("/read") for a in ci_actions), "Task4: storage is read-only")
check("Microsoft.ManagedIdentity/userAssignedIdentities/assign/action" not in ci_actions, "Task4: ci cannot attach identities (PassRole equivalent)")
check('principal_id       = azuread_service_principal.programmatic["ci"].object_id' in sub_a, "Task4: roles assigned to ci identity")
check(sub_a.count("scope = \"${local.app_rg_id}/providers/") == 4, "Task4: every ci assignment is on a single resource")

# Task 5
aws_fixed = strip(read("Task5-bugfix/aws/main.tf"))
check("arn:aws:iam::000000000000:role/roleB" in aws_fixed and ":user/roleB" not in aws_fixed, "Task5 (AWS): principal fixed to role/roleB")
check('Resource = "*"' not in aws_fixed and "${var.bucket_name}/*" in aws_fixed, "Task5 (AWS): S3 scoped to one bucket + objects")
az_fixed = strip(read("Task5-bugfix/azure/main.tf"))
check("azuread_user" not in az_fixed and "azurerm_user_assigned_identity.role_b.principal_id" in az_fixed, "Task5 (Azure): principal is roleB's managed identity")
check("/containers/" in az_fixed and 'scope                = "/subscriptions/' not in az_fixed, "Task5 (Azure): scope is one container")
notes = read("NOTES.md")
for h in ("Task 1", "Task 2", "Task 3", "Task 4", "Task 5", "Q1", "Q2"):
    check(h in notes, "NOTES.md covers %s" % h)

# ------------------------------------------------------ optional terraform
tf = shutil.which("terraform")
if tf:
    r = subprocess.run([tf, "fmt", "-check", "-recursive", ROOT], capture_output=True, text=True)
    check(r.returncode == 0, "terraform fmt -check" + ("" if r.returncode == 0 else " -> " + r.stdout.strip()))
    for d in ROOTS:
        p = os.path.join(ROOT, d)
        r = subprocess.run([tf, "init", "-backend=false", "-input=false"], cwd=p, capture_output=True, text=True)
        if r.returncode == 0:
            r = subprocess.run([tf, "validate", "-no-color"], cwd=p, capture_output=True, text=True)
        check(r.returncode == 0, "terraform validate: %s" % d + ("" if r.returncode == 0 else " -> " + (r.stderr or r.stdout).strip()[-800:]))
else:
    print("NOTE: terraform not on PATH - skipped fmt/init/validate (CI runs them).")

for m in passes:
    print("PASS  " + m)
for m in failures:
    print("FAIL  " + m)
print("\n%d passed, %d failed" % (len(passes), len(failures)))
sys.exit(1 if failures else 0)


