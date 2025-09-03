# Get operators compatible with OLMv1
# Must support AllNamespaces mode and no webhooks
# See https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html-single/extensions/index
#     https://developers.redhat.com/articles/2025/06/02/manage-operators-clusterextensions-olm-v1

# opm CLI: https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/latest/
echo Getting operator index...
opm render registry.redhat.io/redhat/redhat-operator-index:v4.19 >redhat-operator-index.v4.19.json

echo Checking which operators support AllNamespaces...
cat redhat-operator-index.v4.19.json | jq -r --arg pkg "" ' select(.schema == "olm.bundle" and (.package == $pkg or $pkg == "")) | {package:.package, name:.name, image:.image, supportsAllNamespaces: (.properties[] | select(.type == "olm.csv.metadata").value.installModes[] | select(.type == "AllNamespaces").supported == true)} ' >allNamespaces.json

echo Getting operator bundle files one by one...
mkdir -p bundles
for name in $(cat allNamespaces.json | jq -r '.name'); do
    image=$(cat allNamespaces.json | jq -r "select(.name == \"$name\") .image")
    echo $name - $image
    opm render $image > bundles/$name.json
done

echo Checking which operators need webhooks
bash -c 'cat bundles/*.json' | jq '{package, name, image, requiresWebhooks: (.properties[] | select(.type == "olm.bundle.object").value.data | @base64d | fromjson | select(.kind == "ClusterServiceVersion").spec.webhookdefinitions != null)}' > webhooks.json

# Compatibility list
echo Compabilitiy list: compatibility.txt
jq -s 'group_by(.name)[] | reduce .[] as $item ({}; . *= $item) | . *= {"compatible": ((.requiresWebhooks | not) and .supportsAllNamespaces)} | {name,compatible}' allNamespaces.json webhooks.json | jq -r '"\(.name) \(.compatible)"' | sort >compatibility.txt

# OLMv1 supported operators list
echo Compatible operators: olmv1-compatible.txt
jq -s 'group_by(.name)[] | reduce .[] as $item ({}; . *= $item) | . *= {"compatible": ((.requiresWebhooks | not) and .supportsAllNamespaces)} | {name,compatible}' allNamespaces.json webhooks.json | jq -r '. | select(.compatible == true) | .name' | sort -u >olmv1-compatible.txt

