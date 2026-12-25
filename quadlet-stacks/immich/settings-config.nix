# Immich config.json settings
# When OIDC is enabled, the config is templated with gomplate at runtime.
# We use custom delimiters [[ ]] for gomplate to avoid conflict with Immich's {{ }} syntax.
{
  lib,
  stackCommon,
  localMlEnabled ? true,
  ...
}: let
  storageTemplate = "{{y}}/{{y}}-{{MM}}-{{dd}}/{{filename}}";
in {
  backup = {
    database = {
      cronExpression = "0 02 * * *";
      enabled = true;
      keepLastAmount = 14;
    };
  };

  ffmpeg = {
    accel = "qsv";
    accelDecode = true;
    acceptedAudioCodecs = [
      "aac"
      "mp3"
      "opus"
      "pcm_s16le"
    ];
    acceptedContainers = [
      "mov"
      "ogg"
      "webm"
    ];
    acceptedVideoCodecs = [
      "hevc"
      "h264"
    ];
    bframes = -1;
    cqMode = "auto";
    crf = 23;
    gopSize = 0;
    maxBitrate = "0";
    preferredHwDevice = "auto";
    preset = "ultrafast";
    refs = 0;
    targetAudioCodec = "aac";
    targetResolution = "original";
    targetVideoCodec = "hevc";
    temporalAQ = false;
    threads = 0;
    tonemap = "hable";
    transcode = "required";
    twoPass = false;
  };

  image = {
    colorspace = "p3";
    extractEmbedded = false;
    fullsize = {
      enabled = false;
      format = "jpeg";
      quality = 80;
    };
    preview = {
      format = "jpeg";
      quality = 80;
      size = 1440;
    };
    thumbnail = {
      format = "webp";
      quality = 80;
      size = 250;
    };
  };

  job = {
    backgroundTask = {
      concurrency = lib.mkDefault 5;
    };
    editor = {
      concurrency = lib.mkDefault 2;
    };
    faceDetection = {
      concurrency = lib.mkDefault 2;
    };
    integrityCheck = {
      concurrency = lib.mkDefault 1;
    };
    library = {
      concurrency = lib.mkDefault 5;
    };
    metadataExtraction = {
      concurrency = lib.mkDefault 5;
    };
    migration = {
      concurrency = lib.mkDefault 5;
    };
    notifications = {
      concurrency = lib.mkDefault 5;
    };
    ocr = {
      concurrency = lib.mkDefault 1;
    };
    search = {
      concurrency = lib.mkDefault 5;
    };
    sidecar = {
      concurrency = lib.mkDefault 5;
    };
    smartSearch = {
      concurrency = lib.mkDefault 2;
    };
    thumbnailGeneration = {
      concurrency = lib.mkDefault 3;
    };
    videoConversion = {
      concurrency = lib.mkDefault 1;
    };
    workflow = {
      concurrency = lib.mkDefault 5;
    };
  };

  library = {
    scan = {
      cronExpression = "0 0 * * *";
      enabled = true;
    };
    watch = {
      enabled = false;
    };
  };

  logging = {
    enabled = true;
    level = "log";
  };

  machineLearning = {
    clip = {
      enabled = true;
      modelName = "ViT-B-32__openai";
    };
    duplicateDetection = {
      enabled = true;
      maxDistance = 0.01;
    };
    enabled = lib.mkDefault true;
    facialRecognition = {
      enabled = true;
      maxDistance = 0.5;
      minFaces = 3;
      minScore = 0.7;
      modelName = "buffalo_l";
    };
    urls = lib.mkDefault (lib.optional localMlEnabled "http://immich-machine-learning:3003");
  };

  map = {
    darkStyle = "https://tiles.immich.cloud/v1/style/dark.json";
    enabled = true;
    lightStyle = "https://tiles.immich.cloud/v1/style/light.json";
  };

  metadata = {
    faces = {
      import = false;
    };
  };

  newVersionCheck = {
    enabled = true;
  };

  notifications = {
    smtp = {
      enabled = stackCommon.smtp.host != null;
      from =
        if (stackCommon.smtp.fromAddress != null)
        then "[[ file.Read `" + (toString stackCommon.smtp.fromAddress) + "` | strings.TrimSpace ]]"
        else "";
      replyTo = "";
      transport = {
        host =
          if (stackCommon.smtp.host != null)
          then stackCommon.smtp.host
          else "";
        ignoreCert = false;
        password =
          if (stackCommon.smtp.password != null)
          then "[[ file.Read `" + (toString stackCommon.smtp.password) + "` | strings.TrimSpace ]]"
          else "";
        port = 587;
        username =
          if (stackCommon.smtp.username != null)
          then "[[ file.Read `" + (toString stackCommon.smtp.username) + "` | strings.TrimSpace ]]"
          else "";
      };
    };
  };

  passwordLogin = {
    enabled = false;
  };

  reverseGeocoding = {
    enabled = true;
  };

  server = {
    externalDomain = "";
    loginPageMessage = "";
    publicUsers = true;
  };

  storageTemplate = {
    enabled = true;
    hashVerificationEnabled = true;
    template = storageTemplate;
  };

  templates = {
    email = {
      albumInviteTemplate = "";
      albumUpdateTemplate = "";
      welcomeTemplate = "";
    };
  };

  theme = {
    customCss = "";
  };

  trash = {
    days = 30;
    enabled = true;
  };

  user = {
    deleteDelay = 7;
  };
}
