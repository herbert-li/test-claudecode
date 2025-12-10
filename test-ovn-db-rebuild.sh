!#/bin/bash
oc debug node/${NODE} -- chroot /host /bin/bash -c 'rm -f /var/lib/ovn-ic/etc/ovn*.db ; systemctl restart ovs-vswitchd ovsdb-server'
oc -n openshift-ovn-kubernetes delete pod -l app=ovnkube-node --field-selector=spec.nodeName=${NODE} --wait=true
oc wait pod --for=condition=ContainersReady --timeout=600s -n openshift-ovn-kubernetes -l app=ovnkube-node --field-selector=spec.nodeName=${NODE}
