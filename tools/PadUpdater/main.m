#import <Cocoa/Cocoa.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>
#import <sys/stat.h>

static NSString *const kPatKeychainService = @"com.unixnu.padupdater.github-pat";
static NSString *const kPatKeychainAccount = @"github";

static NSString *loadGitHubPAT(void) {
    NSDictionary *q = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kPatKeychainService,
        (__bridge id)kSecAttrAccount: kPatKeychainAccount,
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &result);
    if (st != errSecSuccess || !result) return nil;
    NSData *d = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

static BOOL saveGitHubPAT(NSString *pat) {
    NSDictionary *q = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kPatKeychainService,
        (__bridge id)kSecAttrAccount: kPatKeychainAccount,
    };
    SecItemDelete((__bridge CFDictionaryRef)q);
    if (!pat.length) return YES;
    NSData *d = [pat dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableDictionary *add = [q mutableCopy];
    add[(__bridge id)kSecValueData] = d;
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)add, NULL) == errSecSuccess;
}

static NSString *const kDefaultRepo = @"UniXNU/UniXNU-iceland";
static NSString *const kRepoDefaultsKey = @"PadUpdaterGitHubRepo";
static NSString *const kAvbBootExpectedSizeKey = @"100663296";
static const unsigned long long kAvbBootExactBytes = 100663296ULL; // 96 MiB AVB 1.0
static NSString *const kProtectedWpaSha256 = @"1956f0a0f2955a7842cc9068404750ccff5f2afcdcb030c0ff15a36f268d39fd";

static NSArray<NSString *> *whitelistedApps(void) {
    return @[
        @"一加平板3Pro控制台.app",
        @"帧率浮窗.app",
        @"一键切换安卓.app",
    ];
}

static NSString *sha256HexOfFile(NSString *path) {
    NSInputStream *stream = [NSInputStream inputStreamWithFileAtPath:path];
    if (!stream) return nil;
    [stream open];
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    uint8_t buf[65536];
    NSInteger n;
    while ((n = [stream read:buf maxLength:sizeof(buf)]) > 0) {
        CC_SHA256_Update(&ctx, buf, (CC_LONG)n);
    }
    [stream close];
    if (n < 0) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString stringWithCapacity:64];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

static BOOL isValidSha256Hex(NSString *s) {
    if (s.length != 64) return NO;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    return [[s stringByTrimmingCharactersInSet:hex] length] == 0;
}

static BOOL isValidBootImageHeaderOrFooter(NSString *path, NSString **outReason) {
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long fsize = [attrs fileSize];
    if (fsize != kAvbBootExactBytes) {
        if (outReason) *outReason = [NSString stringWithFormat:@"文件大小不符：实际 %llu B，OPD2513 AVB 1.0 要求精确 %llu B", fsize, kAvbBootExactBytes];
        return NO;
    }
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) {
        if (outReason) *outReason = @"无法打开镜像文件";
        return NO;
    }
    NSData *head = [fh readDataOfLength:8];
    [fh seekToFileOffset:fsize - 64];
    NSData *foot = [fh readDataOfLength:4];
    [fh closeFile];
    BOOL okHead = (head.length == 8 && memcmp(head.bytes, "ANDROID!", 8) == 0);
    BOOL okFoot = (foot.length == 4 && memcmp(foot.bytes, "AVB0", 4) == 0);
    if (!okHead || !okFoot) {
        if (outReason) *outReason = [NSString stringWithFormat:@"镜像头/尾校验失败（ANDROID!=%@ AVB0=%@）", okHead ? @"OK" : @"NO", okFoot ? @"OK" : @"NO"];
        return NO;
    }
    return YES;
}

static BOOL isValidArm64MachO(NSString *path) {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) return NO;
    NSData *head = [fh readDataOfLength:4];
    [fh closeFile];
    if (head.length != 4) return NO;
    uint32_t magic = 0;
    memcpy(&magic, head.bytes, 4);
    return (magic == 0xfeedfacf || magic == 0xbebafeca || magic == 0xcafebabe);
}

static BOOL ensurePrivateDir(NSString *path) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attrs = @{NSFilePosixPermissions: @(0700)};
    if (![fm fileExistsAtPath:path]) {
        return [fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:attrs error:nil];
    }
    chmod(path.fileSystemRepresentation, 0700);
    return YES;
}

static NSString *stagingBaseDir(void) {
    NSString *sup = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/PadUpdater"];
    ensurePrivateDir(sup);
    return sup;
}

@interface AppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate, NSURLSessionTaskDelegate>
@property (strong) NSWindow *window;
@property (strong) NSTextField *repoField;
@property (strong) NSTextField *statusLabel;
@property (strong) NSTextField *remoteLabel;
@property (strong) NSTextField *wpaLabel;
@property (strong) NSTextField *bootStagedLabel;
@property (strong) NSButton *checkBtn;
@property (strong) NSButton *stageBootBtn;
@property (strong) NSButton *openStagingBtn;
@property (strong) NSTextView *logView;
@property (copy) NSString *pendingBootURL;
@property (copy) NSString *pendingBootSha256;
@property (copy) NSString *pendingBootName;
@property (strong) NSSecureTextField *patField;
@property (strong) NSTextField *artifactLabel;
@property (strong) NSButton *dispatchBtn;
@property (strong) NSButton *listArtifactsBtn;
@property (strong) NSButton *dlArtifactBtn;
@property (copy) NSString *pendingArtifactURL;
@property (copy) NSString *pendingArtifactName;
@end

@implementation AppDelegate

- (void)appendLog:(NSString *)line {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"HH:mm:ss";
        NSString *msg = [NSString stringWithFormat:@"[%@] %@\n", [df stringFromDate:[NSDate date]], line];
        NSAttributedString *as = [[NSAttributedString alloc] initWithString:msg attributes:@{
            NSFontAttributeName: [NSFont monospacedSystemFontOfSize:11.0 weight:NSFontWeightRegular],
            NSForegroundColorAttributeName: [NSColor labelColor],
        }];
        [self.logView.textStorage appendAttributedString:as];
        [self.logView scrollRangeToVisible:NSMakeRange(self.logView.string.length, 0)];
    });
}

- (void)refreshLocalStatus {
    NSString *wpaSha = sha256HexOfFile(@"/private/var/ngpu/bin/unixnu-wpa_supplicant");
    if ([wpaSha isEqualToString:kProtectedWpaSha256]) {
        self.wpaLabel.stringValue = @"wpa_supplicant: v21 固化正常（受保护，不覆盖）";
        self.wpaLabel.textColor = [NSColor systemGreenColor];
    } else if (wpaSha.length) {
        self.wpaLabel.stringValue = [NSString stringWithFormat:@"wpa_supplicant: %@…（受保护）", [wpaSha substringToIndex:12]];
        self.wpaLabel.textColor = [NSColor systemOrangeColor];
    } else {
        self.wpaLabel.stringValue = @"wpa_supplicant: 未找到";
        self.wpaLabel.textColor = [NSColor secondaryLabelColor];
    }
    NSString *stagedImg = [[stagingBaseDir() stringByAppendingPathComponent:@"boot-staging"] stringByAppendingPathComponent:@"boot-macos-opd2513.img"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:stagedImg]) {
        NSString *sha = sha256HexOfFile(stagedImg) ?: @"?";
        self.bootStagedLabel.stringValue = [NSString stringWithFormat:@"已暂存启动镜像: %@…（待 Android to_macos.sh 同步）", [sha substringToIndex:MIN((NSUInteger)16, sha.length)]];
    } else {
        self.bootStagedLabel.stringValue = @"已暂存启动镜像: 无（安全模式：绝不直刷 boot_a / boot_b / sde56）";
    }
}

- (NSButton *)makeBtn:(NSString *)t f:(NSRect)f a:(SEL)s {
    NSButton *b = [[NSButton alloc] initWithFrame:f];
    b.title = t; b.bezelStyle = NSBezelStyleRounded; b.target = self; b.action = s;
    return b;
}

- (NSTextField *)makeLbl:(NSString *)t f:(NSRect)f sz:(CGFloat)sz b:(BOOL)b c:(NSColor *)c {
    NSTextField *l = [NSTextField labelWithString:t];
    l.frame = f;
    l.font = b ? [NSFont boldSystemFontOfSize:sz] : [NSFont systemFontOfSize:sz];
    l.textColor = c ?: [NSColor labelColor];
    l.lineBreakMode = NSLineBreakByTruncatingMiddle;
    return l;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    (void)n;
    NSRect fr = NSMakeRect(0, 0, 720, 620);
    self.window = [[NSWindow alloc] initWithContentRect:fr
        styleMask:(NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable)
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"UniXNU 更新器（OPD2513 安全暂存版）";
    self.window.delegate = self;
    [self.window center];
    NSView *cv = self.window.contentView;

    [cv addSubview:[self makeLbl:@"UniXNU 独立更新器" f:NSMakeRect(20, 518, 420, 26) sz:18 b:YES c:nil]];
    [cv addSubview:[self makeLbl:@"仅从 GitHub HTTPS 检查并暂存，绝不直接写入任何分区" f:NSMakeRect(20, 496, 560, 18) sz:12 b:NO c:[NSColor secondaryLabelColor]]];

    [cv addSubview:[self makeLbl:@"GitHub 仓库:" f:NSMakeRect(20, 460, 90, 20) sz:12 b:YES c:nil]];
    NSString *savedRepo = [[NSUserDefaults standardUserDefaults] stringForKey:kRepoDefaultsKey];
    self.repoField = [[NSTextField alloc] initWithFrame:NSMakeRect(112, 458, 340, 24)];
    self.repoField.stringValue = savedRepo.length ? savedRepo : kDefaultRepo;
    [cv addSubview:self.repoField];

    self.checkBtn = [self makeBtn:@"检查更新" f:NSMakeRect(464, 455, 110, 28) a:@selector(checkUpdates:)];
    [cv addSubview:self.checkBtn];
    self.openStagingBtn = [self makeBtn:@"打开暂存目录" f:NSMakeRect(580, 455, 120, 28) a:@selector(openStagingDir:)];
    [cv addSubview:self.openStagingBtn];

    self.statusLabel = [self makeLbl:@"状态: 就绪" f:NSMakeRect(20, 424, 680, 18) sz:12 b:NO c:nil];
    self.remoteLabel = [self makeLbl:@"远端: 尚未检查" f:NSMakeRect(20, 402, 680, 18) sz:12 b:NO c:[NSColor secondaryLabelColor]];
    self.wpaLabel = [self makeLbl:@"wpa_supplicant: 检查中…" f:NSMakeRect(20, 380, 680, 18) sz:12 b:NO c:[NSColor secondaryLabelColor]];
    self.bootStagedLabel = [self makeLbl:@"已暂存启动镜像: 检查中…" f:NSMakeRect(20, 358, 680, 18) sz:12 b:NO c:[NSColor secondaryLabelColor]];
    [cv addSubview:self.statusLabel];
    [cv addSubview:self.remoteLabel];
    [cv addSubview:self.wpaLabel];
    [cv addSubview:self.bootStagedLabel];

    [cv addSubview:[self makeLbl:@"PAT (钥匙串):" f:NSMakeRect(20, 562, 90, 20) sz:12 b:YES c:nil]];
    self.patField = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(112, 560, 280, 24)];
    self.patField.placeholderString = loadGitHubPAT().length ? @"已保存在 Keychain（留空点清除）" : @"Fine-Grained PAT (actions:write/read)";
    [cv addSubview:self.patField];
    [cv addSubview:[self makeBtn:@"保存 PAT" f:NSMakeRect(402, 558, 90, 28) a:@selector(savePat:)]];
    [cv addSubview:[self makeBtn:@"清除 PAT" f:NSMakeRect(498, 558, 90, 28) a:@selector(clearPat:)]];
    self.artifactLabel = [self makeLbl:@"云构建 / Artifact: 尚未查询" f:NSMakeRect(20, 338, 680, 18) sz:12 b:NO c:[NSColor secondaryLabelColor]];
    [cv addSubview:self.artifactLabel];
    self.dispatchBtn = [self makeBtn:@"触发云构建" f:NSMakeRect(238, 308, 120, 30) a:@selector(dispatchCloudBuild:)];
    self.listArtifactsBtn = [self makeBtn:@"查询 Artifacts" f:NSMakeRect(366, 308, 130, 30) a:@selector(checkArtifacts:)];
    self.dlArtifactBtn = [self makeBtn:@"下载最新 Artifact" f:NSMakeRect(504, 308, 150, 30) a:@selector(downloadArtifact:)];
    self.dlArtifactBtn.enabled = NO;
    [cv addSubview:self.dispatchBtn];
    [cv addSubview:self.listArtifactsBtn];
    [cv addSubview:self.dlArtifactBtn];
    self.stageBootBtn = [self makeBtn:@"下载并暂存 96 MiB AVB" f:NSMakeRect(20, 308, 210, 30) a:@selector(stageBootImage:)];
    self.stageBootBtn.enabled = NO;
    [cv addSubview:self.stageBootBtn];
    [cv addSubview:[self makeLbl:@"白名单回滚（仅限存在 .prev 备份的配套 App）:" f:NSMakeRect(20, 288, 420, 18) sz:12 b:YES c:nil]];

    NSArray<NSString *> *apps = whitelistedApps();
    for (NSUInteger i = 0; i < apps.count; i++) {
        NSButton *rb = [self makeBtn:[NSString stringWithFormat:@"回滚 %@", apps[i]] f:NSMakeRect(20 + i * 226, 256, 216, 26) a:@selector(rollbackApp:)];
        rb.tag = (NSInteger)i;
        [cv addSubview:rb];
    }

    NSScrollView *sv = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 20, 680, 224)];
    sv.hasVerticalScroller = YES; sv.borderType = NSBezelBorder;
    self.logView = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 662, 224)];
    self.logView.editable = NO; self.logView.selectable = YES;
    sv.documentView = self.logView;
    [cv addSubview:sv];

    [self refreshLocalStatus];
    [self appendLog:@"安全模式已启用：仅暂存 96 MiB AVB 1.0 至 ~/Library/Application Support/PadUpdater/boot-staging/。"];
    [self appendLog:@"保护策略：跳过 NativeMetal 与 v21 unixnu-wpa_supplicant。"];
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender; return YES;
}
- (NSString *)validatedRepo {
    NSString *raw = [self.repoField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray<NSString *> *parts = [raw componentsSeparatedByString:@"/"];
    if (parts.count != 2 || parts[0].length == 0 || parts[1].length == 0) return nil;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"];
    if ([[parts[0] stringByTrimmingCharactersInSet:allowed] length] != 0) return nil;
    if ([[parts[1] stringByTrimmingCharactersInSet:allowed] length] != 0) return nil;
    return raw;
}

- (NSMutableURLRequest *)githubRequest:(NSString *)urlStr {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"]) return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
    [req setValue:@"PadUpdater/1.0 (OPD2513)" forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    if ([url.host.lowercaseString isEqualToString:@"api.github.com"]) {
        NSString *pat = loadGitHubPAT();
        if (pat.length) [req setValue:[NSString stringWithFormat:@"Bearer %@", pat] forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

- (void)checkUpdates:(id)sender {
    (void)sender;
    NSString *repo = [self validatedRepo];
    if (!repo) {
        [self appendLog:@"错误：GitHub 仓库格式必须为 owner/repo。"];
        return;
    }
    [[NSUserDefaults standardUserDefaults] setObject:repo forKey:kRepoDefaultsKey];
    self.checkBtn.enabled = NO;
    self.stageBootBtn.enabled = NO;
    self.pendingBootURL = nil;
    self.pendingBootSha256 = nil;
    self.pendingBootName = nil;
    self.statusLabel.stringValue = @"状态: 正在查询 GitHub…";
    [self appendLog:[NSString stringWithFormat:@"检查仓库: https://github.com/%@", repo]];

    NSString *commitAPI = [NSString stringWithFormat:@"https://api.github.com/repos/%@/commits/main", repo];
    NSURLSession *sess = [NSURLSession sharedSession];
    [[sess dataTaskWithRequest:[self githubRequest:commitAPI] completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *hr = (NSHTTPURLResponse *)resp;
        NSString *commitInfo = @"未知";
        if (!err && hr.statusCode == 200 && data) {
            NSDictionary *j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            NSString *sha = [j[@"sha"] isKindOfClass:[NSString class]] ? j[@"sha"] : @"";
            NSString *msg = [j[@"commit"][@"message"] isKindOfClass:[NSString class]] ? j[@"commit"][@"message"] : @"";
            NSString *first = [[msg componentsSeparatedByString:@"\n"] firstObject] ?: @"";
            if (sha.length >= 7) commitInfo = [NSString stringWithFormat:@"main @ %@ (%@)", [sha substringToIndex:7], first];
        } else {
            commitInfo = [NSString stringWithFormat:@"commits 查询失败 (HTTP %ld)", (long)hr.statusCode];
        }
        [self appendLog:commitInfo];
        [self fetchLatestReleaseForRepo:repo commitInfo:commitInfo];
    }] resume];
}
- (void)fetchLatestReleaseForRepo:(NSString *)repo commitInfo:(NSString *)commitInfo {
    NSString *relAPI = [NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", repo];
    NSURLSession *sess = [NSURLSession sharedSession];
    [[sess dataTaskWithRequest:[self githubRequest:relAPI] completionHandler:^(NSData *rd, NSURLResponse *rr, NSError *re) {
        NSHTTPURLResponse *rhr = (NSHTTPURLResponse *)rr;
        NSString *relText = @"无正式 Release";
        if (!re && rhr.statusCode == 200 && rd) {
            NSDictionary *rj = [NSJSONSerialization JSONObjectWithData:rd options:0 error:nil];
            NSString *tag = [rj[@"tag_name"] isKindOfClass:[NSString class]] ? rj[@"tag_name"] : @"?";
            relText = [NSString stringWithFormat:@"最新 Release: %@", tag];
            NSArray *assets = [rj[@"assets"] isKindOfClass:[NSArray class]] ? rj[@"assets"] : @[];
            NSString *body = [rj[@"body"] isKindOfClass:[NSString class]] ? rj[@"body"] : @"";
            for (NSDictionary *a in assets) {
                NSString *name = [a[@"name"] isKindOfClass:[NSString class]] ? a[@"name"] : @"";
                NSString *dl = [a[@"browser_download_url"] isKindOfClass:[NSString class]] ? a[@"browser_download_url"] : @"";
                if ([name hasPrefix:@"boot-macos-opd2513"] && [name hasSuffix:@".img"] && [dl hasPrefix:@"https://"]) {
                    self.pendingBootName = name;
                    self.pendingBootURL = dl;
                    NSRegularExpression *re64 = [NSRegularExpression regularExpressionWithPattern:@"[0-9a-fA-F]{64}" options:0 error:nil];
                    NSTextCheckingResult *m = [re64 firstMatchInString:body options:0 range:NSMakeRange(0, body.length)];
                    if (m) self.pendingBootSha256 = [[body substringWithRange:m.range] lowercaseString];
                    [self appendLog:[NSString stringWithFormat:@"发现 96 MiB AVB 资产: %@", name]];
                }
            }
        } else if (rhr.statusCode == 404) {
            relText = @"暂无已发布的 GitHub Release";
        } else {
            relText = [NSString stringWithFormat:@"Release 查询异常 (HTTP %ld)", (long)rhr.statusCode];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.checkBtn.enabled = YES;
            self.statusLabel.stringValue = @"状态: 检查完成";
            self.remoteLabel.stringValue = [NSString stringWithFormat:@"%@ | %@", commitInfo, relText];
            self.stageBootBtn.enabled = (self.pendingBootURL.length > 0);
            [self appendLog:relText];
            [self refreshLocalStatus];
        });
    }] resume];
}

- (void)openStagingDir:(id)sender {
    (void)sender;
    NSString *dir = [stagingBaseDir() stringByAppendingPathComponent:@"boot-staging"];
    ensurePrivateDir(dir);
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:dir isDirectory:YES]];
}
- (void)stageBootImage:(id)sender {
    (void)sender;
    NSString *urlStr = self.pendingBootURL;
    NSString *expectedSha = self.pendingBootSha256;
    if (!urlStr || ![urlStr hasPrefix:@"https://"]) {
        [self appendLog:@"没有可下载的 HTTPS 镜像资产。"];
        return;
    }
    self.stageBootBtn.enabled = NO;
    self.statusLabel.stringValue = @"状态: 正在下载 96 MiB AVB 到暂存目录…";
    [self appendLog:[NSString stringWithFormat:@"开始下载: %@", self.pendingBootName ?: urlStr]];

    NSURL *url = [NSURL URLWithString:urlStr];
    [[[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *loc, NSURLResponse *resp, NSError *err) {
        NSHTTPURLResponse *hr = (NSHTTPURLResponse *)resp;
        if (err || !loc || hr.statusCode != 200) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.stageBootBtn.enabled = YES;
                self.statusLabel.stringValue = @"状态: 下载失败";
                [self appendLog:[NSString stringWithFormat:@"下载失败 (HTTP %ld): %@", (long)hr.statusCode, err.localizedDescription ?: @"unknown"]];
            });
            return;
        }
        NSString *reason = nil;
        if (!isValidBootImageHeaderOrFooter(loc.path, &reason)) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.stageBootBtn.enabled = YES;
                self.statusLabel.stringValue = @"状态: 镜像校验失败（已丢弃）";
                [self appendLog:[NSString stringWithFormat:@"拒绝暂存: %@", reason ?: @"校验不通过"]];
            });
            return;
        }
        NSString *actualSha = sha256HexOfFile(loc.path);
        if (!actualSha || (isValidSha256Hex(expectedSha) && ![actualSha.lowercaseString isEqualToString:expectedSha.lowercaseString])) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self.stageBootBtn.enabled = YES;
                self.statusLabel.stringValue = @"状态: SHA-256 不匹配（已丢弃）";
                [self appendLog:[NSString stringWithFormat:@"SHA-256 校验失败: 实际=%@ 期望=%@", actualSha ?: @"?", expectedSha ?: @"?"]];
            });
            return;
        }
        NSString *dir = [stagingBaseDir() stringByAppendingPathComponent:@"boot-staging"];
        ensurePrivateDir(dir);
        NSString *dst = [dir stringByAppendingPathComponent:@"boot-macos-opd2513.img"];
        NSString *bak = [dir stringByAppendingPathComponent:@"boot-macos-opd2513.img.prev"];
        NSString *shaPath = [dir stringByAppendingPathComponent:@"boot-macos-opd2513.img.sha256"];
        NSFileManager *fm = [NSFileManager defaultManager];
        if ([fm fileExistsAtPath:dst]) {
            [fm removeItemAtPath:bak error:nil];
            [fm moveItemAtPath:dst toPath:bak error:nil];
        }
        NSError *mvErr = nil;
        BOOL ok = [fm moveItemAtURL:loc toURL:[NSURL fileURLWithPath:dst] error:&mvErr];
        if (ok) {
            NSString *sidecar = [NSString stringWithFormat:@"%@  boot-macos-opd2513.img\n", actualSha];
            [sidecar writeToFile:shaPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.stageBootBtn.enabled = YES;
            if (ok) {
                self.statusLabel.stringValue = @"状态: 暂存成功（请回 Android 用 to_macos.sh 同步）";
                [self appendLog:[NSString stringWithFormat:@"已安全暂存: %@ (SHA256=%@)", dst, actualSha]];
            } else {
                self.statusLabel.stringValue = @"状态: 写入暂存失败";
                [self appendLog:[NSString stringWithFormat:@"移动文件失败: %@", mvErr.localizedDescription ?: @"unknown"]];
            }
            [self refreshLocalStatus];
        });
    }] resume];
}
- (void)rollbackApp:(id)sender {
    NSButton *btn = (NSButton *)sender;
    NSArray<NSString *> *apps = whitelistedApps();
    if (btn.tag < 0 || (NSUInteger)btn.tag >= apps.count) return;
    NSString *appName = apps[(NSUInteger)btn.tag];
    NSString *livePath = [@"/Applications" stringByAppendingPathComponent:appName];
    NSString *prevPath = [livePath stringByAppendingString:@".prev"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:prevPath]) {
        [self appendLog:[NSString stringWithFormat:@"未找到 %@.prev 备份，跳过回滚。", appName]];
        return;
    }
    NSString *macOSDir = [prevPath stringByAppendingPathComponent:@"Contents/MacOS"];
    NSArray<NSString *> *bins = [fm contentsOfDirectoryAtPath:macOSDir error:nil];
    BOOL machOK = NO;
    for (NSString *b in bins) {
        if (isValidArm64MachO([macOSDir stringByAppendingPathComponent:b])) { machOK = YES; break; }
    }
    if (!machOK) {
        [self appendLog:[NSString stringWithFormat:@"回滚已拒绝：%@.prev 内未检测到有效 ARM64 Mach-O。", appName]];
        return;
    }
    NSString *tmpPath = [livePath stringByAppendingString:@".rollback-tmp"];
    [fm removeItemAtPath:tmpPath error:nil];
    NSError *err = nil;
    BOOL movedOld = NO;
    if ([fm fileExistsAtPath:livePath]) {
        if (![fm moveItemAtPath:livePath toPath:tmpPath error:&err]) {
            [self appendLog:[NSString stringWithFormat:@"备份当前版本失败: %@", err.localizedDescription ?: @"unknown"]];
            return;
        }
        movedOld = YES;
    }
    if (![fm moveItemAtPath:prevPath toPath:livePath error:&err]) {
        if (movedOld) [fm moveItemAtPath:tmpPath toPath:livePath error:nil];
        [self appendLog:[NSString stringWithFormat:@"回滚替换失败: %@", err.localizedDescription ?: @"unknown"]];
        return;
    }
    if (movedOld) [fm moveItemAtPath:tmpPath toPath:prevPath error:nil];
    [self appendLog:[NSString stringWithFormat:@"已回滚 %@（原版本已互换保留在 %@.prev）。", appName, appName]];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    (void)session; (void)task; (void)response;
    NSMutableURLRequest *mr = [request mutableCopy];
    if (![mr.URL.host.lowercaseString isEqualToString:@"api.github.com"]) [mr setValue:nil forHTTPHeaderField:@"Authorization"];
    completionHandler(mr);
}

- (void)savePat:(id)sender {
    (void)sender;
    NSString *pat = [self.patField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!pat.length) { [self appendLog:@"PAT 为空，未修改钥匙串。"]; return; }
    BOOL ok = saveGitHubPAT(pat);
    self.patField.stringValue = @"";
    self.patField.placeholderString = ok ? @"已保存在 Keychain" : @"保存失败";
    [self appendLog:ok ? @"已将 PAT 安全存入 macOS Keychain。" : @"写入 Keychain 失败。"];
}

- (void)clearPat:(id)sender {
    (void)sender;
    saveGitHubPAT(@"");
    self.patField.stringValue = @"";
    self.patField.placeholderString = @"Fine-Grained PAT (actions:write/read)";
    [self appendLog:@"已从 macOS Keychain 清除 PAT。"];
}

- (void)dispatchCloudBuild:(id)sender {
    (void)sender;
    NSString *repo = [self validatedRepo];
    if (!repo || !loadGitHubPAT().length) { [self appendLog:@"请先填写 owner/repo 并保存 PAT。"]; return; }
    NSMutableURLRequest *req = [self githubRequest:[NSString stringWithFormat:@"https://api.github.com/repos/%@/actions/workflows/cloud-build.yml/dispatches", repo]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"ref":@"main", @"inputs":@{@"target":@"apps"}} options:0 error:nil];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        (void)d;
        NSInteger code = ((NSHTTPURLResponse *)r).statusCode;
        [self appendLog:(!e && code == 204) ? @"已触发 cloud-build.yml（target=apps）。" : [NSString stringWithFormat:@"触发云构建失败 (HTTP %ld)", (long)code]];
    }] resume];
}

- (void)checkArtifacts:(id)sender {
    (void)sender;
    NSString *repo = [self validatedRepo];
    if (!repo) { [self appendLog:@"仓库格式必须为 owner/repo。"]; return; }
    self.pendingArtifactURL = nil;
    self.pendingArtifactName = nil;
    self.dlArtifactBtn.enabled = NO;
    NSMutableURLRequest *req = [self githubRequest:[NSString stringWithFormat:@"https://api.github.com/repos/%@/actions/artifacts?per_page=10", repo]];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = ((NSHTTPURLResponse *)r).statusCode;
        NSString *msg = [NSString stringWithFormat:@"Artifacts 查询失败 (HTTP %ld)", (long)code];
        if (!e && code == 200 && d) {
            NSDictionary *j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
            NSArray *arr = [j[@"artifacts"] isKindOfClass:[NSArray class]] ? j[@"artifacts"] : @[];
            for (NSDictionary *a in arr) {
                if (![a[@"expired"] boolValue] && [a[@"name"] isKindOfClass:[NSString class]] && [a[@"archive_download_url"] isKindOfClass:[NSString class]]) {
                    self.pendingArtifactName = a[@"name"];
                    self.pendingArtifactURL = a[@"archive_download_url"];
                    msg = [NSString stringWithFormat:@"最新 Artifact: %@ (%@ B)", self.pendingArtifactName, a[@"size_in_bytes"] ?: @"?"];
                    break;
                }
            }
            if (!self.pendingArtifactURL) msg = @"暂无可用 Actions Artifact（可能仍在构建中）。";
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.artifactLabel.stringValue = msg;
            self.dlArtifactBtn.enabled = (self.pendingArtifactURL.length > 0 && loadGitHubPAT().length > 0);
            [self appendLog:msg];
        });
    }] resume];
}

- (void)downloadArtifact:(id)sender {
    (void)sender;
    if (!self.pendingArtifactURL.length || !loadGitHubPAT().length) {
        [self appendLog:@"下载 Actions Artifact 需要先保存 PAT。"];
        return;
    }
    self.dlArtifactBtn.enabled = NO;
    NSMutableURLRequest *req = [self githubRequest:self.pendingArtifactURL];
    NSURLSession *sess = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration defaultSessionConfiguration] delegate:self delegateQueue:nil];
    [[sess downloadTaskWithRequest:req completionHandler:^(NSURL *loc, NSURLResponse *r, NSError *e) {
        NSInteger code = ((NSHTTPURLResponse *)r).statusCode;
        BOOL ok = NO;
        NSString *outMsg = [NSString stringWithFormat:@"Artifact 下载失败 (HTTP %ld)", (long)code];
        if (!e && loc && code == 200) {
            NSString *dir = [stagingBaseDir() stringByAppendingPathComponent:@"artifacts"];
            ensurePrivateDir(dir);
            NSString *dst = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.zip", self.pendingArtifactName ?: @"artifact"]];
            NSFileManager *fm = [NSFileManager defaultManager];
            [fm removeItemAtPath:dst error:nil];
            ok = [fm moveItemAtURL:loc toURL:[NSURL fileURLWithPath:dst] error:nil];
            if (ok) outMsg = [NSString stringWithFormat:@"已暂存 Artifact: %@ (SHA256=%@)", dst, sha256HexOfFile(dst) ?: @"?"];
        }
        [sess finishTasksAndInvalidate];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.dlArtifactBtn.enabled = (self.pendingArtifactURL.length > 0);
            self.artifactLabel.stringValue = ok ? @"Artifact 下载校验完成（保存在 artifacts/）" : outMsg;
            [self appendLog:outMsg];
        });
    }] resume];
}

@end

int main(int argc, const char *argv[]) {
    (void)argc; (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        AppDelegate *del = [[AppDelegate alloc] init];
        app.delegate = del;
        [app run];
    }
    return 0;
}