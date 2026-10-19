# Container stage for building server and web component of Habitica
FROM node:20 AS build

WORKDIR /usr/src/habitica

# Install dependencies first, so this layer is cached unless they change.
# Build script shared with rockcraft.yaml: scripts/container-build.sh
# change the build there, not here.
COPY ["package.json", "package-lock.json", "./"]
COPY ["website/client/package.json", "website/client/package-lock.json", "./website/client/"]
COPY scripts/container-build.sh scripts/container-build.sh
RUN bash scripts/container-build.sh deps

# Make the source code available in the container
COPY --exclude=.git --exclude=Dockerfile . /usr/src/habitica

# Assets, configuration, and compilation of server and client
RUN bash scripts/container-build.sh build



# Container for providing the build server component of Habitica
FROM node:20 AS server

ENV NODE_ENV=production

COPY --from=build /usr/src/habitica/node_modules /var/lib/habitica/node_modules

COPY --from=build /usr/src/habitica/i18n_cache/ /var/lib/habitica/i18n_cache/
COPY --from=build /usr/src/habitica/content_cache/ /var/lib/habitica/content_cache/

COPY --from=build /usr/src/habitica/website/ /var/lib/habitica/website/

COPY --from=build /usr/src/habitica/package.json /var/lib/habitica/package.json
COPY --from=build /usr/src/habitica/config.json /var/lib/habitica/config.json


# Copy the scripts and cron job for resetting group dailies on a daily basis
RUN mkdir -p /var/lib/habitica/scripts/
COPY --from=build /usr/src/habitica/scripts/team-cron.js /var/lib/habitica/scripts/team-cron.js
COPY --from=build /usr/src/habitica/scripts/team-cron/run-team-cron.js /var/lib/habitica/
RUN apt-get update && apt-get -y install cron
RUN mkdir -p /etc/cron.d
COPY --from=build /usr/src/habitica/scripts/team-cron/habiticateamcron /etc/cron.d/habiticateamcron
RUN chmod 0644 /etc/cron.d/habiticateamcron
RUN crontab /etc/cron.d/habiticateamcron

CMD sh -c 'printenv | grep -v "no_proxy" >> /etc/environment && /etc/init.d/cron start && node /var/lib/habitica/website/transpiled-babel/index.js'


# Container for providing the build web component of Habitica
FROM caddy AS client

COPY --from=build /usr/src/habitica/website/client/dist /var/www

ENV BACKEND_SERVER=server:3000

RUN echo -e ":80 {\n\
	@backend not {\n\
		path /static/audio/\n\
		path /static/css/\n\
		path /static/emails/\n\
		path /static/icons/\n\
		path /static/img/\n\
		path /static/js/\n\
		path /static/mobileApp/*\n\
		path /static/merch/\n\
		path /static/npc/\n\
		path /static/presskit/\n\
		path /index.html\n\
	}\n\
\n\
	root * /var/www\n\
	header /static/mobileApp/* Cache-Control \"public, max-age=2592000\"\n\
	reverse_proxy @backend {\$BACKEND_SERVER:server:3000}\n\
	file_server\n\
}" > /etc/caddy/Caddyfile
