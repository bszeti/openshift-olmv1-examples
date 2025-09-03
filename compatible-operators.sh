# Get operators compatible with OLMv1
# Must support AllNamespaces mode and no webhooks
# See https://docs.redhat.com/en/documentation/openshift_container_platform/4.19/html-single/extensions/index
#     https://developers.redhat.com/articles/2025/06/02/manage-operators-clusterextensions-olm-v1

# opm CLI: https://mirror.openshift.com/pub/openshift-v4/x86_64/clients/ocp/latest/

# Catalogs in the cluster
catalogs=$(oc get clustercatalogs.olm.operatorframework.io  -ojsonpath='{.items[*].spec.source.image.ref}')
# registry.redhat.io/redhat/certified-operator-index:v4.19 
# registry.redhat.io/redhat/community-operator-index:v4.19
# registry.redhat.io/redhat/redhat-marketplace-index:v4.19
# registry.redhat.io/redhat/redhat-operator-index:v4.19




# Start of catalog loop
for catalog in $catalogs; do


echo Getting operator index $catalog
catalogname=$(basename $catalog)
opm render $catalog > index-$catalogname.json

echo Checking which operators support AllNamespaces...
cat index-$catalogname.json | jq -r --arg pkg "" ' select(.schema == "olm.bundle" and (.package == $pkg or $pkg == "")) | {package:.package, name:.name, image:.image, supportsAllNamespaces: (.properties[] | select(.type == "olm.csv.metadata").value.installModes[] | select(.type == "AllNamespaces").supported == true)} ' >allNamespaces-$catalogname.json

echo Getting operator bundle files one by one...
mkdir -p bundles/$catalogname

for name in $(cat allNamespaces-$catalogname.json | jq -r '.name'); do
    image=$(cat allNamespaces-$catalogname.json | jq -r "select(.name == \"$name\") .image")
    echo $name - $image
    opm render $image > bundles/$catalogname/$name.json &
    # Pacing...
    sleep 0.1
done

echo Checking which operators need webhooks
bash -c "cat bundles/$catalogname/*.json" | jq '{package, name, image, requiresWebhooks: (.properties[] | select(.type == "olm.bundle.object").value.data | @base64d | fromjson | select(.kind == "ClusterServiceVersion").spec.webhookdefinitions != null)}' > webhooks-$catalogname.json

# Compatibility list
echo Compatibility list: compatibility-$catalogname.txt
jq -s 'group_by(.name)[] | reduce .[] as $item ({}; . *= $item) | . *= {"compatible": ((.requiresWebhooks | not) and .supportsAllNamespaces)} | {name,compatible}' allNamespaces-$catalogname.json webhooks-$catalogname.json | jq -r '"\(.name) \(.compatible)"' | sort >compatibility-$catalogname.txt

# OLMv1 supported operators list
echo Compatible operators: olmv1-compatible-$catalogname.txt
jq -s 'group_by(.name)[] | reduce .[] as $item ({}; . *= $item) | . *= {"compatible": ((.requiresWebhooks | not) and .supportsAllNamespaces)} | {name,compatible}' allNamespaces-$catalogname.json webhooks-$catalogname.json | jq -r '. | select(.compatible == true) | .name' | sort -u >olmv1-compatible-$catalogname.txt

# End of catalog loop
done

# Cleanup
# rm *.json; rm *.txt; rm -rf bundles