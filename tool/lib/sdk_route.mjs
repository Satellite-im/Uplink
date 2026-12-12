/**
 * What the site's blocks on the box say of the SDK's drop-in chat (site/sdk/, put there by tool/sdk-chat.mjs). A page on
 * another site that names the script's hash (`integrity`, `crossorigin`) runs it only where this header lets that page
 * read it; without it the browser blocks the script. Anyone may read it: it is public, and nothing is sent with the ask.
 * A pinned file never changes, so a browser keeps it; one that isn't there is not kept as missing (`file`).
 *
 * tool/deploy-site.mjs writes these lines with the whole block; tool/deploy-sdk-route.mjs adds them alone.
 */
export const sdkRoute = (site) => `	# The SDK's drop-in chat (tool/lib/sdk_route.mjs): read by pages on other sites, which check its hash.
	@sdkpinned {
		path_regexp sdkpinned ^/sdk/uplink-chat-[0-9A-Za-z.-]+-[0-9a-f]+\\.js$
		file {
			root ${site}
		}
	}
	handle @sdkpinned {
		root * ${site}
		header Access-Control-Allow-Origin "*"
		header Cache-Control "public, max-age=31536000, immutable"
		header X-Content-Type-Options "nosniff"
		file_server
	}
	@sdkchat path /sdk/uplink-chat.js
	handle @sdkchat {
		root * ${site}
		header Access-Control-Allow-Origin "*"
		header Cache-Control "no-cache"
		header X-Content-Type-Options "nosniff"
		file_server
	}
`;
