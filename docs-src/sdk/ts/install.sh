# Not on npm yet: build it from the repository, then add it to your project.
git clone https://github.com/UplinkMessenger/uplink-sdk
cd uplink-sdk/js && npm install && npm run build && cd -
npm install ./uplink-sdk/js
