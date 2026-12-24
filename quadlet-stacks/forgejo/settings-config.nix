{
  cfg,
  appCfg,
}: {
  DEFAULT = {
    APP_NAME = "Forgejo";
    RUN_MODE = "prod";
    APP_SLOGAN = "Beyond coding. We Forge.";
    RUN_USER = "git";
    WORK_PATH = cfg.giteaPath;
  };

  repository = {
    ROOT = "${cfg.giteaPath}/git/repositories";
  };

  "repository.local" = {
    LOCAL_COPY_PATH = "${cfg.giteaPath}/tmp/local-repo";
  };

  "repository.upload" = {
    TEMP_PATH = "${cfg.giteaPath}/uploads";
  };

  server = {
    APP_DATA_PATH = cfg.giteaPath;
    DOMAIN = appCfg.meta.externalHost or "";
    SSH_DOMAIN = appCfg.meta.externalHost or "";
    ROOT_URL = appCfg.meta.externalUrl or "";
    HTTP_PORT = 3000;
    DISABLE_SSH = false;
    START_SSH_SERVER = true;
    SSH_PORT = cfg.sshPort;
    SSH_LISTEN_PORT = 2222;
    LFS_START_SERVER = true;
    OFFLINE_MODE = true;
    LANDING_PAGE = "login";
  };

  indexer = {
    ISSUE_INDEXER_PATH = "${cfg.giteaPath}/indexers/issues.bleve";
  };

  session = {
    PROVIDER = "file";
    PROVIDER_CONFIG = "${cfg.giteaPath}/sessions";
  };

  picture = {
    AVATAR_UPLOAD_PATH = "${cfg.giteaPath}/avatars";
    REPOSITORY_AVATAR_UPLOAD_PATH = "${cfg.giteaPath}/repo-avatars";
  };

  attachment = {
    PATH = "${cfg.giteaPath}/attachments";
  };

  log = {
    MODE = "console";
    LEVEL = "warn";
    # LOGGER_ROUTER_MODE = "none";
    ROOT_PATH = "${cfg.giteaPath}/log";
  };

  security = {
    INSTALL_LOCK = true;
    REVERSE_PROXY_LIMIT = 1;
    REVERSE_PROXY_TRUSTED_PROXIES = "*";
    PASSWORD_HASH_ALGO = "pbkdf2_hi";
  };

  service = {
    DISABLE_REGISTRATION = false;
    ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
    ENABLE_PASSWORD_SIGNIN_FORM = false;
    ENABLE_BASIC_AUTHENTICATION = false;
    REQUIRE_SIGNIN_VIEW = cfg.requireSignInView;
    REGISTER_EMAIL_CONFIRM = false;
    ENABLE_NOTIFY_MAIL = false;
    ENABLE_CAPTCHA = false;
    DEFAULT_KEEP_EMAIL_PRIVATE = false;
    DEFAULT_ALLOW_CREATE_ORGANIZATION = true;
    DEFAULT_ENABLE_TIMETRACKING = true;
    NO_REPLY_ADDRESS = "noreply.localhost";
  };

  lfs = {
    PATH = "${cfg.giteaPath}/git/lfs";
  };

  mailer = {
    ENABLED = false;
  };

  "cron.update_checker" = {
    ENABLED = true;
  };

  "repository.pull-request" = {
    DEFAULT_MERGE_STYLE = "merge";
  };

  "repository.signing" = {
    DEFAULT_TRUST_MODEL = "committer";
  };

  openid = {
    ENABLE_OPENID_SIGNIN = false;
    ENABLE_OPENID_SIGNUP = false;
  };

  oauth2_client = {
    ENABLE_AUTO_REGISTRATION = true;
    ACCOUNT_LINKING = "auto";
  };
}
