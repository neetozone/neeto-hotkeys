const defaultConfig = require("@neetohq/neeto-commons-frontend/configs/nanos/eslint/index.js");

const { mergeDeepLeft } = require("ramda");

module.exports = mergeDeepLeft(
  {
    rules: {
      "@neetohq/neeto/no-missing-localization": "off",
    },
  },
  defaultConfig
);
