import { uiAccessibleString } from '../common/UiAccessibility';
import { ChatJoinSettings } from './ChatJoinSettings';
import { ChatJoinRequestsPanel } from './ChatJoinRequestsPanel';
import { ChatJoinRequestPage, hostedJoinControlAvailable, hostedJoinPolicy } from '../../core/chat/ChatJoinControl';
import { ChatJoinDecision } from '../../core/chat/ChatModels';
import { UiPaneSheet, UiPaneSheetDetent } from '../common/UiPaneSheet';
import { HomeGroupRow } from '../../core/chat/HomeGroupRows';
import { ChatConversationList } from './ChatConversationList';
import { ChatSlowmode } from './ChatSlowmode';
import { conversationPins, PIN_REVISION } from '../../core/chat/ConversationPins';
import { WallpaperLayer } from '../WallpaperLayer';
import { UiPanelHeading } from '../common/UiNavigation';
import { UiCard, UiListGroup, UiListRow } from '../common/UiList';
import { UiActionButton, UiActionKind, UiIconButton } from '../common/UiActions';
import { GlassListDivider } from '../common/GlassListDivider';
import { UI_ICON_SIZE_STANDARD, UI_SPACE_GROUP, UI_SPACE_INLINE, UI_SPACE_PAGE, UI_TOUCH_TARGET_MIN } from '../UiKit';
import { UiInlineError } from '../common/UiStatus';
import { uiToast } from '../common/UiOverlay';
import { uiConfirm, uiConfirmCopy } from '../common/UiOverlay';
import { ChatHomeAuthIdentity, captureChatHomeAccount } from '../../core/chat/ChatHomeAccount';
import { ChatHostMediaResolver, ChatHostMediaOpen } from '../../core/chat/ChatHostMedia';
import { common } from '@kit.AbilityKit';
import { AuthStore } from '../../core/auth/AuthStore';
import { SecureStore } from '../../core/storage/SecureStore';
import { ChatStore } from '../../core/chat/ChatStore';
import { ChatServerApi } from '../../core/chat/ChatServerApi';
import { ChatResourceAdapter, ChatRemoteInvoke, ChatResource, ChatResourceBlock, ChatResourceAction } from '../../core/chat/ChatResourceAdapter';
import { ChatHostDirectory } from '../../core/chat/ChatHostDirectory';
import { ChatResourceStore, ChatHostOutbox } from '../../core/chat/ChatResourceStore';
import { ChatInviteServices, createOfficialChatInviteServices } from '../../core/chat/ChatInviteServices';
import { ChatInviteServiceScope } from '../../core/chat/ChatInviteShares';
import { ChatAttachmentPicker } from '../../core/chat/ChatAttachmentPicker';
import { createChatAuthenticatedRequest, createAuthenticatedCloudRequest } from '../../core/chat/ChatAuthenticatedRequest';
import { pickChatAvatar } from '../../core/chat/ChatAvatarPicker';
import { ChatOwnedTaskTarget } from '../../core/chat/ChatCards';
import { ChatWorkspace } from '../../pages/chat/ChatWorkspace';
import { ChatResourceWorkspace } from '../../pages/chat/ChatResourceWorkspace';
import { ChatSettingsPanel, confirmGroupSettingsDiscard } from './ChatSettingsPanel';
import { ChatIconButton, ChatTextButton, ChatSegmented } from './ChatChrome';
import { ChatInvitePanel } from './ChatInvitePanel';
import { ChatGroupCreatePanel } from './ChatGroupCreatePanel';
import { TeammateRosterEntry } from '../../core/tasks/TeammateRoster';
import { ResourceItem } from '../../core/resources/ResourceModels';
import { recordOrEmpty, readStr } from '../../core/tasks/TaskModels';
import { chatStrings, chatActionStrings, chatErrorText, chatDestructiveText } from '../../core/chat/ChatStrings';

export type ChatHomePushListener=(deviceId:string,channel:string,payload:Object|undefined)=>void;
export type ChatHomePushSubscribe=(listener:ChatHomePushListener)=>()=>void;
interface ChatHomeLabels { cloud:string;host:string;create:string;choose:string }
function homeLabels(locale:string):ChatHomeLabels{
  let w:string[];
  if(locale.startsWith('zh-TW')||locale.startsWith('zh-Hant'))w=['雲端群聊','電腦群聊','新建群聊','請選擇電腦'];
  else if(locale.startsWith('zh'))w=['云端群聊','电脑群聊','新建群聊','请选择电脑'];
  else w=['Cloud chats','Computer groups','Create group','Choose a computer'];
  return {cloud:w[0],host:w[1],create:w[2],choose:w[3]};
}
/** Instance-owned native composition only. Auth, cloud Store/API and host transport remain root-owned. */
interface ChatHomeHeaderBinding {
  title: string;
  onBack: () => void;
  backEnabled: boolean;
  showCreate: boolean;
}

@Component
export struct ChatHomePanel {
  @Prop conversationKeyboardInset: number = 0;
  @Prop conversationBottomInset: number = 0;
  @StorageProp(PIN_REVISION) pinRevision: number = 0;
  cloudStore:ChatStore|null=null;
  cloudApi:ChatServerApi|null=null;
  auth:AuthStore|null=null;
  secureStore:SecureStore|null=null;
  current:()=>boolean=():boolean=>false;
  resourceInvoke:ChatRemoteInvoke|null=null;
  subscribePush:ChatHomePushSubscribe|null=null;
  subscribeStatus?: (listener: (status: string) => void) => () => void;
  relayOnline: () => boolean = (): boolean => true;
  private offStatus?: () => void;
  @Prop @Watch('receiveInitialInvitation') initialInvitation:string='';
  @Prop initialGroupId:string='';
  @Prop initialCloudRoomId: string = '';
  @Prop homeDirectory: boolean = false;
  @Prop passiveGroupRestore: boolean = false;
  onToggleConversationDrawer?: () => void;
  onRestoredInteraction: () => void = (): void => {};
  onUnavailableRestore: () => void = (): void => {};
  onGroupSelection: (device: string, group: string) => void = (): void => {};
  @Prop groupOnlineDevices: string[] = [];
  @Prop homeGroups: Map<string, HomeGroupRow> = new Map();
  @Prop directoryKeys: string[] = [];
  @Prop directoryCompanions: Map<string, TeammateRosterEntry> = new Map();
  /** 首页「+ → 新建群聊」选定电脑后的一次性入口；每次点击递增，0 表示没有。 */
  @Prop @Watch('receiveInitialCreate') initialCreate:number=0;
  @Prop @Watch('reconcile') scopeKey:string='';
  @Prop @Watch('reconcile') foreground:boolean=true;
  @Prop @Watch('sourceChanged') selectedDevice:string='';
  @Prop locale:string='zh-CN';
  @Prop region:string='cn';
  @Prop realm:string='cn';
  @Prop chatBaseUrl:string='https://chat.cindy.app';
  @Prop shareBaseUrl:string='';
  @Prop ossBaseUrl:string='';
  @Prop localCompanions:TeammateRosterEntry[]=[];
  deviceName:(deviceId:string)=>string=(_device:string):string=>'';
  canControlDevice:(deviceId:string)=>boolean=(_device:string):boolean=>false;
  onLocalCompanion:(entry:TeammateRosterEntry)=>void=(_entry:TeammateRosterEntry):void=>{};
  onOwnedTask:(target:ChatOwnedTaskTarget)=>void=(_target:ChatOwnedTaskTarget):void=>{};
  onMedia:(room:string,id:string)=>void=(_room:string,_id:string):void=>{};
  resolveHostMedia:ChatHostMediaResolver=async(_device:string,_reference:string,_thumbnail:boolean):Promise<string>=>'';
  onHostMedia:ChatHostMediaOpen=(_device:string,_reference:string,_name:string,_mime:string):void=>{};
  onClose:()=>void=():void=>{};
  @Prop title:string='';
  onSelectDevice:(()=>void)|null=null;
  onCloudVisibility:(visible:boolean,listVisible:boolean)=>void=(_visible:boolean,_list:boolean):void=>{};
  @State private mode:string='cloud';
  @State private ready:boolean=false;
  @State private version:number=0;
  @State private error:string='';
  @State private settingsOpen: boolean = false;
  @State private hostJoinRequestsOpen: boolean = false;
  @State private hostJoinPolicyError: string = '';
  @State private hostName:string='';
  @State private hostBusy:boolean=false;
  @State private directoryGroup: HomeGroupRow | null = null;
  private alive:boolean=false;
  private generation:number=0;
  private hostNavigation:number=0;
  private prepared:string='';
  private invitationSeen:string='';
  private createSeen:string='';
  private invitationNavigating:string='';
  private offInvitation:(()=>void)|null=null;
  private activeHostDevice: string = '';
  registerBack: (handler: (() => boolean) | undefined) => void = () => {};
  private hostSource:string='';
  private services:ChatInviteServices|null=null;
  private picker:ChatAttachmentPicker|null=null;
  private storage:SecureStore|null=null;
  private directory:ChatHostDirectory|null=null;
  private adapter:ChatResourceAdapter|null=null;
  private host:ChatResourceStore|null=null;
  private offCloud:(()=>void)|null=null;
  private offHostDrain:(()=>void)|null=null;
  private offHost:(()=>void)|null=null;
  private offDirectory:(()=>void)|null=null;
  private offPush:(()=>void)|null=null;
  private closeTail:Promise<void>=Promise.resolve();
  aboutToAppear():void{
    if (this.homeDirectory || this.directGroup()) this.registerBack((): boolean => this.groupBack());
    this.alive=true;this.offCloud=this.cloudStore?.onChanged(():void=>{if(this.alive){this.version++;this.syncCloudVisibility();this.checkCloudRestore();}})??null;
    this.offPush=this.subscribePush?.((device:string,channel:string,payload:Object|undefined):void=>this.push(device,channel,payload))??null;
    this.offStatus = this.subscribeStatus?.((status: string): void => {
      if (!this.current() || this.mode !== 'host') return;
      if (status !== 'online') this.host?.disconnect();
      else if (this.foreground) void this.host?.refresh();
    });
    this.reconcile();
  }
  aboutToDisappear():void{if(this.homeDirectory||this.directGroup())this.registerBack(undefined);this.alive=false;this.generation++;this.offCloud?.();this.offPush?.();this.offStatus?.();this.offDirectory?.();this.offHost?.();this.offInvitation?.();this.services?.dispose();this.picker?.dispose();this.directory?.dispose();this.releaseHost();this.onCloudVisibility(false,false);}
  private syncCloudVisibility(): void {
    const cloud = this.mode === 'cloud' && !this.pendingHostGroup();
    this.onCloudVisibility(this.alive && this.foreground && cloud,
      cloud && !this.directGroup() && this.cloudStore?.page === null);
  }
  private cloudScope():string{
    const auth=this.auth,store=this.cloudStore;
    return auth&&store?JSON.stringify([this.region,this.realm,store.owner,auth.cacheAccountId,auth.sessionEpoch,this.chatBaseUrl,this.shareBaseUrl,this.ossBaseUrl]):'';
  }
  private reconcile():void{
    if(!this.alive)return;this.syncCloudVisibility();if(!this.foreground||!this.current())return;
    const cloudScope=this.cloudScope();
    if(this.prepared!==cloudScope||!this.ready){this.prepared=cloudScope;this.prepare();}
    else {
      this.sourceChanged();this.receiveInitialInvitation();this.receiveInitialCreate();
      const invitation=this.services?.invitation,joined=invitation?.joinedRoom;
      if(this.mode==='invite'&&invitation?.phase==='joined'&&joined){this.invitationJoined(joined);return;}
      if(this.mode==='host-list')this.directory?.refresh();else if(this.mode==='host' && this.relayOnline())void this.host?.refresh();
    }
  }
  private async prepare():Promise<void>{
    const g=++this.generation,store=this.cloudStore,api=this.cloudApi,auth=this.auth;
    this.ready=false;this.invitationSeen='';this.offInvitation?.();this.offInvitation=null;this.services?.dispose();this.picker?.dispose();this.releaseHost();this.offDirectory?.();this.directory?.dispose();this.adapter?.dispose();this.directory=null;this.adapter=null;this.hostSource='';
    this.offCloud?.();this.offCloud=store?.onChanged(():void=>{if(this.alive){this.version++;this.syncCloudVisibility();this.checkCloudRestore();}})??null;
    if(!store||!api||!auth||!this.current()){this.error='CHAT_UNAVAILABLE';return;}
    const accountCurrent=captureChatHomeAccount(new ChatHomeAuthIdentity(auth),this.current);
    const live=():boolean=>this.alive&&g===this.generation&&accountCurrent();
    try{
      const context=this.getUIContext().getHostContext() as common.UIAbilityContext;
      const storage=this.secureStore??new SecureStore();if(!this.secureStore)await storage.init(context);
      if(!live())return;this.storage=storage;
      const scope:ChatInviteServiceScope={region:this.region,realm:this.realm,shareBaseUrl:this.shareBaseUrl||undefined,current:live};
      this.services=createOfficialChatInviteServices(store.owner,api,auth,scope);
      this.offInvitation=this.services.invitation.onChanged(():void=>{if(live()){this.version++;if(this.services?.invitation.phase!=='joining')this.receiveInitialInvitation();}});
      this.picker=new ChatAttachmentPicker(context,createChatAuthenticatedRequest(auth,this.chatBaseUrl,live),live);
      this.mode='cloud';this.ready=true;this.error='';this.sourceChanged();
      if (this.directGroup()) await this.openGroupDetail();
      else if (this.homeDirectory) { this.mode = 'home-directory'; this.syncCloudVisibility(); }
      else{this.receiveInitialInvitation();this.receiveInitialCreate();this.syncCloudVisibility();}
      if(!this.incomingVisible() && !this.homeDirectory && !this.initialGroupId && !this.initialCloudRoomId)await store.ensureConversations();
    }catch(e){if(live())this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';}
  }
  private incomingVisible():boolean{return this.mode==='invite';}
  private receiveInitialInvitation():void{
    const link=this.initialInvitation.trim();if(!link){this.invitationSeen='';return;}
    if(!this.alive||!this.ready||!this.foreground||!this.current()||!this.services)return;
    const key=JSON.stringify([this.prepared,link]);if(key===this.invitationSeen)return;
    if(this.services.invitation.phase==='joining')return;
    // This is an explicit incoming invite intent. Enter PREVIEW only; accept stays
    // exclusively in ChatInvitePanel's user-click handler.
    this.invitationSeen=key;this.releaseHost();this.mode='invite';this.syncCloudVisibility();
    this.services.invitation.read(link);
  }
  private async invitationJoined(id:string):Promise<void>{
    const store=this.cloudStore,g=this.generation,key=this.invitationSeen;
    if(!store||!this.alive||!this.foreground||!this.current()||this.invitationNavigating===id)return;
    this.invitationNavigating=id;
    try{
      await store.loadConversations();
      if(!this.alive||g!==this.generation||!this.current()||!this.foreground||this.mode!=='invite'||key!==this.invitationSeen)return;
      this.mode='cloud';this.syncCloudVisibility();await store.open(id);
      if (this.alive && g === this.generation && store.page?.snapshot.room.id === id) this.onGroupSelection('', id);
    }catch(e){if(this.alive&&g===this.generation)this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';}
    finally{if(this.invitationNavigating===id)this.invitationNavigating='';}
  }
  private closeInvitation():void{if(this.services?.invitation.phase==='joining')return;this.mode='cloud';this.syncCloudVisibility();this.cloudStore?.ensureConversations().catch((e:Object):void=>{if(this.alive)this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';});}
  private scopedInvoke(source: string = this.selectedDevice):ChatRemoteInvoke{
    const g=this.generation,invoke=this.resourceInvoke,auth=this.auth;
    const accountCurrent=auth?captureChatHomeAccount(new ChatHomeAuthIdentity(auth),this.current):():boolean=>false;
    return async(device:string,channel:string,args:Object[]):Promise<Object|undefined>=>{
      if(!this.alive||g!==this.generation||!accountCurrent()||!this.foreground||!invoke)throw new Error('OWNER_CHANGED');
      if(device!==source||(device!==this.selectedDevice&&device!==this.activeHostDevice)||!this.canControlDevice(device))throw new Error('PERMISSION_DENIED');
      const result=await invoke(device,channel,args);
      if(!this.alive||g!==this.generation||!accountCurrent()||(device!==this.selectedDevice&&device!==this.activeHostDevice))throw new Error('OWNER_CHANGED');return result;
    };
  }
  private sourceChanged():void{
    if(!this.alive||!this.ready)return;
    const source=JSON.stringify([this.scopeKey,this.selectedDevice]);if(source===this.hostSource)return;this.hostSource=source;
    this.offDirectory?.();this.directory?.dispose();this.adapter?.dispose();this.releaseHost();this.directory=null;this.adapter=null;
    if(this.mode.startsWith('host')||this.mode==='create')this.mode='cloud';
    if(this.selectedDevice&&this.resourceInvoke){
      const adapter=new ChatResourceAdapter(this.scopedInvoke(),this.selectedDevice,this.locale);this.adapter=adapter;
      this.directory=new ChatHostDirectory(adapter,this.locale,():boolean=>this.alive&&this.current()&&this.foreground);
      this.offDirectory=this.directory.onChanged(():void=>{this.version++;});
    }this.syncCloudVisibility();this.receiveInitialCreate();
  }
  /** 只在当前电脑的来源已建好后进入；同一账号、电脑与点击只进入一次，不覆盖正在查看的邀请。 */
  private receiveInitialCreate():void{
    const token=this.initialCreate;
    if(token<=0||!this.alive||!this.ready||!this.foreground||!this.current()||!this.selectedDevice||this.mode==='invite')return;
    if(this.hostSource!==JSON.stringify([this.scopeKey,this.selectedDevice]))return;
    const key=JSON.stringify([this.prepared,this.selectedDevice,token]);if(key===this.createSeen)return;
    this.createSeen=key;this.showCreate();
  }
  private releaseHost():void{
    this.hostNavigation++;const old=this.host,remove=this.offHostDrain;this.offHost?.();this.offHost=null;this.offHostDrain=null;this.host=null;this.activeHostDevice='';
    if(old){const drain=old.shutdown();this.closeTail=this.closeTail.catch(():void=>{}).then(():Promise<void>=>drain).then(():void=>{remove?.();},():void=>{remove?.();});}
  }
  private async showHostList():Promise<void>{if(!this.selectedDevice){this.onSelectDevice?.();return;}if(!this.directory){this.hostSource='';this.sourceChanged();}this.mode='host-list';this.syncCloudVisibility();this.releaseHost();await this.directory?.refresh();}
  private async showCreate():Promise<void>{if(!this.selectedDevice){this.onSelectDevice?.();return;}if(!this.directory){this.hostSource='';this.sourceChanged();}try{if(!await this.directory?.probe())throw new Error('UNSUPPORTED_OPERATION');this.mode='create';this.error='';this.syncCloudVisibility();}catch(e){this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';}}
  homeHostOnline: (device: string) => boolean = (_device: string): boolean => false;

  private directGroup(): boolean {
    return !!(this.initialGroupId || this.initialCloudRoomId || this.directoryGroup);
  }

  private pendingHostGroup(): boolean {
    return this.mode === 'cloud' && !!(this.initialGroupId || this.directoryGroup?.deviceId);
  }

  private openHomeGroup(group: HomeGroupRow): void {
    if (group.deviceId && !this.homeHostOnline(group.deviceId)) return;
    this.getUIContext().getFocusController().clearFocus();
    this.directoryGroup = group;
    this.onGroupSelection(group.deviceId, group.id);
    this.mode = 'cloud';
    this.syncCloudVisibility();
    void this.openGroupDetail();
  }

  private async openGroupDetail(): Promise<void> {
    const group = this.directoryGroup;
    const id = group?.id ?? (this.initialGroupId || this.initialCloudRoomId);
    const device = group?.deviceId ?? (this.initialGroupId ? this.selectedDevice : '');
    if (device) {
      await this.openHost(id, device);
    } else {
      await this.cloudStore?.open(id);
    }
  }

  private checkCloudRestore(): void {
    if (!this.passiveGroupRestore || !this.initialCloudRoomId || !this.current()) return;
    const store = this.cloudStore;
    const page = store?.page;
    const room = page?.snapshot.room;
    if (store?.unavailableRoomId === this.initialCloudRoomId ||
      (room?.id === this.initialCloudRoomId && page?.verified !== false && (room.archived || room.dissolved_at))) {
      this.onUnavailableRestore();
    }
  }

  private checkHostedRestore(host: ChatResourceStore): void {
    if (!this.passiveGroupRestore || host !== this.host || !this.current()) return;
    const group = host.groupData();
    if (host.resourceUnavailable || group?.['archived'] === true || !!group?.['dissolvedAt']) this.onUnavailableRestore();
  }

  private retryGroup(): void {
    this.error = '';
    if (this.ready) void this.openGroupDetail();
    else void this.prepare();
  }

  private returnToDirectory(): boolean {
    if (!this.directoryGroup) return false;
    this.directoryGroup = null;
    this.onGroupSelection('', '');
    this.mode = 'home-directory';
    this.error = '';
    this.releaseHost();
    this.cloudStore?.closePage();
    this.syncCloudVisibility();
    return true;
  }

  private closeGroup(): void {
    if (!this.returnToDirectory()) this.onClose();
  }

  private cloudPaneBack?: () => boolean;
  private hostPaneBack?: () => boolean;
  private cloudSettingsClose?: () => void;
  private confirmingHostSettingsClose: boolean = false;

  private hostNameChanged(): boolean {
    return this.hostAction('update') && this.hostName.trim() !== readStr(this.host?.groupData(), 'name').trim();
  }

  private async requestHostSettingsClose(): Promise<void> {
    if (this.hostBusy || this.confirmingHostSettingsClose) return;
    if (this.showHostJoinRequests()) { this.hostJoinRequestsOpen = false; return; }
    if (this.hostNameChanged()) {
      this.confirmingHostSettingsClose = true;
      const discard = await confirmGroupSettingsDiscard(this.getUIContext());
      this.confirmingHostSettingsClose = false;
      if (!discard) return;
    }
    this.settingsOpen = false;
  }

  private groupBack(): boolean {
    if (this.settingsOpen) {
      if (this.mode === 'host') void this.requestHostSettingsClose();
      else this.cloudSettingsClose?.();
      return true;
    }
    if (this.mode === 'cloud' && this.cloudPaneBack?.()) return true;
    if (this.mode === 'host' && this.hostPaneBack?.()) return true;
    return this.returnToDirectory();
  }

  private async openHost(id:string, device: string = this.selectedDevice):Promise<void>{
    const storage=this.storage,owner=this.cloudStore?.owner,g=this.generation;
    if(!device||!storage||!owner)return;this.releaseHost();const nav=this.hostNavigation;await this.closeTail;
    if(!this.alive||g!==this.generation||nav!==this.hostNavigation||!this.current()||!this.cloudStore)return;
    const adapter=new ChatResourceAdapter(this.scopedInvoke(device),device,this.locale),host=new ChatResourceStore(owner,id,adapter,new ChatHostOutbox(storage));
    this.activeHostDevice=device;this.host=host;this.offHostDrain=this.cloudStore?.registerOwnedDrain(():Promise<void>=>host.shutdown())??null;this.offHost=host.onChanged(():void=>{this.version++;this.checkHostedRestore(host);});this.mode='host';this.syncCloudVisibility();
    try{await host.restore();if(!this.alive||g!==this.generation||nav!==this.hostNavigation||!this.current()){await host.shutdown();return;}await host.refresh();
    }
    catch(e){if(this.alive&&g===this.generation&&nav===this.hostNavigation)this.hostOpenFailed(e instanceof Error?e.message:'CHAT_UNAVAILABLE');}
  }
  private hostOpenFailed(error: string): void {
    this.releaseHost();
    this.error = error;
    if (this.directGroup()) {
      this.mode = 'cloud';
      this.syncCloudVisibility();
    }
  }
  private push(device:string,channel:string,payload:Object|undefined):void{
    if(!this.alive||!this.current()||device!==(this.host ? this.activeHostDevice : this.selectedDevice))return;
    if (channel === 'link-closed') {
      if (this.host && payload !== 'revoked') { this.host.disconnect(); return; }
      if (this.host || this.mode === 'host-list') this.hostOpenFailed('SOURCE_OFFLINE');
      this.directory?.dispose(); this.directory = null; this.hostSource = '';
      return;
    }
    if (channel === 'link-opened' && this.foreground && this.mode === 'host' && this.host?.error === 'SOURCE_OFFLINE') {
      void this.host.refresh();
      return;
    }
    if(!this.foreground||channel!=='maker:remote-resources:changed')return;
    const data=recordOrEmpty(payload);if(readStr(data,'collectionId')!=='bot-groups')return;
    if(this.mode==='host-list')this.directory?.refresh();
    const refs=data['resourceRefs'];
    if((this.mode==='host')&&this.host&&(!Array.isArray(refs)||(refs as Object[]).some((r:Object):boolean=>readStr(recordOrEmpty(r),'id')===this.host?.groupId)))this.host.refresh();
  }
  private async confirm(title:string,body:string):Promise<boolean>{return uiConfirm(this.getUIContext(),uiConfirmCopy(title,body,chatActionStrings(this.locale).confirm,chatActionStrings(this.locale).cancel,true));}
  private async avatar():Promise<string>{const auth=this.auth,g=this.generation;if(!auth)return '';const accountCurrent=captureChatHomeAccount(new ChatHomeAuthIdentity(auth),this.current);const live=():boolean=>this.alive&&g===this.generation&&accountCurrent();return pickChatAvatar(createAuthenticatedCloudRequest(auth,this.ossBaseUrl||(this.region==='cn'?'https://oss.cindy.com.cn':'https://oss.cindy.app'),'/api/',live),live);}
  private async hostThumbnail(device:string,reference:string,thumbnail:boolean):Promise<string>{
    const auth=this.auth,g=this.generation,source=this.hostSource,host=this.host;
    if(!auth||!host||!this.alive||!this.foreground||!this.current()||device!==this.activeHostDevice||!this.canControlDevice(device))throw new Error('OWNER_CHANGED');
    const accountCurrent=captureChatHomeAccount(new ChatHomeAuthIdentity(auth),this.current);
    const url=await this.resolveHostMedia(device,reference,thumbnail);
    if(!this.alive||!this.foreground||g!==this.generation||source!==this.hostSource||host!==this.host||!host.isActive()||!accountCurrent()||device!==this.activeHostDevice||!this.canControlDevice(device))throw new Error('OWNER_CHANGED');
    return url;
  }
  private openHostMedia(device:string,reference:string,name:string,mime:string):void{
    if(!this.alive||!this.foreground||!this.current()||!this.host?.isActive()||device!==this.activeHostDevice||!this.canControlDevice(device))return;
    this.onHostMedia(device,reference,name,mime);
  }
  private hostRows(): ResourceItem[] {
    const rows = this.pinRevision >= 0 && this.version >= 0 ? this.directory?.items.slice() ?? [] : [];
    return rows.sort((a: ResourceItem, b: ResourceItem): number => conversationPins.time(b.ref.id) - conversationPins.time(a.ref.id));
  }

  @Builder
  hostPinMenu(id: string) {
    Menu() {
      MenuItem({ content: conversationPins.time(id) ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') })
        .onClick(() => {
          void conversationPins.toggle(id).catch((): void => { this.error = 'CHAT_UNAVAILABLE'; });
        })
    }
  }

  private hostAction(id:string):boolean{return this.host?.resource?.actions?.some((a:ChatResourceAction):boolean=>a.id===id&&a.disabled!==true)??false;}
  private async hostAct(action:string,field:string='',seconds:number=0):Promise<void>{
    if(this.hostBusy)return;const host=this.host;if(!host)return;this.hostBusy=true;
    try{if((action==='leave'||action==='dissolve')&&!await this.confirm(chatActionStrings(this.locale).confirm,chatDestructiveText(this.locale,action,this.hostName)))return;
      const input: Record<string, Object> = {};
      if (action === 'update') {
        const group = host.groupData();
        if (group?.['supportsSettingsManagement'] === true) input['expectedRevision'] = group['revision'];
        if (field) input[field] = seconds;
        else input['name'] = this.hostName.trim();
      }
      await host.perform(action, input);
      if (action === 'leave' || action === 'dissolve') {
        this.settingsOpen = false;
        if (this.directGroup()) this.closeGroup();
        else await this.showHostList();
      }
      this.error = '';
    }catch(e){this.error=e instanceof Error?e.message:'CHAT_UNAVAILABLE';}finally{this.hostBusy=false;}
  }
  private showHostJoinRequests(): boolean {
    return this.mode === 'host' && this.hostJoinRequestsOpen && this.version >= 0 && this.supportsHostJoinControl();
  }
  private supportsHostJoinControl(): boolean {
    return hostedJoinControlAvailable(this.host?.groupData());
  }
  private async updateHostJoinPolicy(input: Record<string, Object>): Promise<void> {
    const host = this.host;
    if (!host || this.hostBusy || !this.relayOnline()) return;
    this.hostBusy = true;
    this.hostJoinPolicyError = '';
    try { await host.joinControl('update', input); }
    catch (error) { this.hostJoinPolicyError = error instanceof Error ? error.message : 'CHAT_UNAVAILABLE'; }
    finally { this.hostBusy = false; }
  }
  private async decideHostJoinRequest(id: string, decision: ChatJoinDecision): Promise<void> {
    const host = this.host;
    if (!host || !this.relayOnline()) throw new Error('CHAT_UNAVAILABLE');
    await host.joinControl('decide-join-request', { 'requestId': id, 'decision': decision });
  }
  private groupHeaderBack(): void {
    if (this.directoryGroup || !this.onToggleConversationDrawer) this.closeGroup();
    else this.onToggleConversationDrawer();
  }
  private cloudBack():void{if(this.directGroup())this.groupHeaderBack();else if(this.cloudStore?.page)this.cloudStore.closePage();else this.onClose();}
  private inCloudConversation():boolean{return this.version>=0&&this.mode==='cloud'&&!!this.cloudStore?.page;}
  private disabledTabs():number[]{const off:number[]=[];if(!this.selectedDevice&&this.onSelectDevice===null)off.push(1);return off;}
  private selectedTabIndex():number{return this.mode==='host-list'?1:0;}
  private tabLabels():string[]{
    const l=homeLabels(this.locale);
    return [l.cloud,this.selectedDevice?`${l.host} · ${this.deviceName(this.selectedDevice)}`:l.choose];
  }
  private selectTab(index:number):void{
    if(index===0){this.mode='cloud';this.cloudStore?.closePage();this.syncCloudVisibility();}
    else this.showHostList();
  }
  /** Single title bar for every chat sub-page: back + title, with the secondary "create" action as a quiet icon. */
  @Builder
  headerBar($$: ChatHomeHeaderBinding){
    Row(){
      ChatIconButton({symbol:$r('sys.symbol.chevron_left'),label:chatStrings(this.locale).back,enable:$$.backEnabled,onTap:$$.onBack})
      Column() { UiPanelHeading({ heading: $$.title }) }.layoutWeight(1)
      if($$.showCreate){ChatIconButton({symbol:$r('sys.symbol.plus'),label:homeLabels(this.locale).create,enable:!!this.selectedDevice&&this.resourceInvoke!==null,onTap:():void=>{this.showCreate();}})}
    }.width('100%').padding({left:4,right:8}).alignItems(VerticalAlign.Center)
  }
  /** Cloud / computer switch; handed to ChatWorkspace so it shares one row with refresh and join. */
  @LocalBuilder
  cloudTabs(){
    ChatSegmented({labels:this.tabLabels(),selected:this.selectedTabIndex(),disabledIndexes:this.disabledTabs(),onSelect:(index:number):void=>{this.selectTab(index);}})
  }
  @State private pullRefreshing: boolean = false;

  private async pullHostRefresh(): Promise<void> {
    if (this.pullRefreshing) return;
    this.pullRefreshing = true;
    try {
      if (!this.directory) { this.hostSource = ''; this.sourceChanged(); }
      const directory = this.directory;
      if (directory) await directory.refresh();
      if (this.alive && this.mode === 'host-list' && (!directory || directory.error)) {
        uiToast(this.getUIContext(), chatErrorText(this.locale, directory?.error || 'CHAT_UNAVAILABLE'));
      }
    } catch (_error) {
      if (this.alive && this.mode === 'host-list') uiToast(this.getUIContext(), chatErrorText(this.locale, 'CHAT_UNAVAILABLE'));
    } finally {
      this.pullRefreshing = false;
    }
  }

  @Builder
  settingsContent() {
    if (this.showHostJoinRequests()) {
      ChatJoinRequestsPanel({ locale: this.locale, writable: this.relayOnline(),
        load: (): Promise<ChatJoinRequestPage> => this.host!.listJoinRequests(),
        decide: (id: string, decision: ChatJoinDecision): Promise<void> => this.decideHostJoinRequest(id, decision) })
    } else if (this.mode === 'host') {
        Column({space:UI_SPACE_GROUP}){
          UiCard({ inset: UI_SPACE_GROUP }) {
          Row({space:UI_SPACE_INLINE}){
            TextInput({text:this.hostName,placeholder:chatActionStrings(this.locale).name}).height(UI_TOUCH_TARGET_MIN).layoutWeight(1).enabled(!this.hostBusy&&this.hostAction('update')).onChange((value:string):void=>{this.hostName=value;})
          }.width('100%')
          }
          if (this.version >= 0 && this.supportsHostJoinControl()) {
            ChatJoinSettings({ policy: hostedJoinPolicy(this.host?.groupData()), busy: this.hostBusy || !this.relayOnline(),
              onOpenRequests: (): void => { this.hostJoinRequestsOpen = true; },
              onUpdate: (input: Record<string, Object>): void => { void this.updateHostJoinPolicy(input); } })
            if (this.hostJoinPolicyError) {
              UiInlineError({ message: this.hostJoinPolicyError.includes('ORG_POLICY_LOCKED') ?
                $r('app.string.v166_join_org_locked') : chatErrorText(this.locale, this.hostJoinPolicyError) })
            }
          }
          if (this.version >= 0 && this.hostAction('update') && this.host?.groupData()?.['supportsSlowmode'] === true) {
            UiListGroup({ heading: $r('app.string.link162_slowmodeSection') }) {
              if (this.host?.groupData()?.['chatMode'] === 'topic') {
                ChatSlowmode({ label: $r('app.string.link162_topicPostSlowmode'), busy: this.hostBusy,
                  seconds: (this.host?.groupData()?.['topicPostSlowmodeSeconds'] as number) ?? 0,
                  change: (value: number) => { void this.hostAct('update', 'topicPostSlowmodeSeconds', value); } })
                GlassListDivider({ start: UI_SPACE_PAGE })
              }
              ChatSlowmode({ label: this.host?.groupData()?.['chatMode'] === 'topic' ?
                $r('app.string.link162_topicReplySlowmode') : $r('app.string.link162_messageSlowmode'), busy: this.hostBusy,
                seconds: (this.host?.groupData()?.['slowmodeSeconds'] as number) ?? 0,
                change: (value: number) => { void this.hostAct('update', 'slowmodeSeconds', value); } })
            }
          }
          if (this.version >= 0 && this.host?.groupData()?.['members']) {
            UiListGroup({ heading: chatActionStrings(this.locale).members }) {
              ForEach(this.host.groupData()?.['members'] as Record<string, Object>[], (member: Record<string, Object>, index: number) => {
                if (index) { GlassListDivider() }
                UiListRow({ label: readStr(member, 'name') })
              }, (member: Record<string, Object>): string => readStr(member, 'id') || readStr(member, 'botId'))
            }
          }
          if(this.hostAction('leave')||this.hostAction('dissolve')){
            UiCard({inset:0}){
              if(this.hostAction('leave')){UiListRow({label:chatActionStrings(this.locale).leave,destructive:true,rowEnabled:!this.hostBusy,onRowClick:():void=>{this.hostAct('leave');}})}
              if(this.hostAction('leave')&&this.hostAction('dissolve')){GlassListDivider({start:UI_SPACE_PAGE})}
              if(this.hostAction('dissolve')){UiListRow({label:chatActionStrings(this.locale).dissolve,destructive:true,rowEnabled:!this.hostBusy,onRowClick:():void=>{this.hostAct('dissolve');}})}
            }
          }
        }.width('100%').padding({left:UI_SPACE_PAGE,right:UI_SPACE_PAGE})
    }
  }

  @Builder
  hostSettingsAction() {
    if (this.hostBusy) {
      LoadingProgress().width(UI_ICON_SIZE_STANDARD).height(UI_ICON_SIZE_STANDARD)
        .accessibilityText($r('app.string.task_detail_saving'))
    } else if (this.showHostJoinRequests()) {
      UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: uiAccessibleString(this.getUIContext(), $r('app.string.v139_home_back')),
        onAction: (): void => { this.hostJoinRequestsOpen = false; } })
    } else if (this.version >= 0 && this.hostNameChanged()) {
      UiActionButton({ label: chatActionStrings(this.locale).save, kind: UiActionKind.Primary, compact: true,
        actionEnabled: !!this.hostName.trim(),
        onAction: (): void => { void this.hostAct('update'); } })
    }
  }

  @Builder
  groupSettingsOverlay() {
    if (this.settingsOpen && this.mode === 'host') {
      UiPaneSheet({ bodyTopAligned: true, heading: this.showHostJoinRequests() ? $r('app.string.v166_join_requests') : chatStrings(this.locale).settings, detent: UiPaneSheetDetent.Medium, canExpand: true,
        keyboardInset: this.conversationKeyboardInset, onRequestClose: (): void => { void this.requestHostSettingsClose(); },
        headerAction: (): void => this.hostSettingsAction(), content: (): void => this.settingsContent() })
    } else if (this.settingsOpen && this.inCloudConversation()) {
      ChatSettingsPanel({ store: this.cloudStore, locale: this.locale, shares: this.services?.shares ?? null,
        keyboardInset: this.conversationKeyboardInset, onClose: (): void => { this.settingsOpen = false; },
        registerClose: (handler: (() => void) | undefined): void => { this.cloudSettingsClose = handler; },
        pickAvatar: (): Promise<string> => this.avatar(),
        confirm: (title: string, body: string): Promise<boolean> => this.confirm(title, body) })
    }
  }

  build(){
    Stack(){
    WallpaperLayer({active:this.foreground})
    if (this.homeDirectory) {
      Column() {
        this.headerBar({
          title: getContext(this).resourceManager.getStringByNameSync('v165_partners_and_groups'),
          onBack: this.onClose,
          backEnabled: true,
          showCreate: true,
        })
        ChatConversationList({ homeDirectory: true, groups: this.homeGroups, groupOnlineDevices: this.groupOnlineDevices, directoryKeys: this.directoryKeys,
          directoryCompanions: this.directoryCompanions, labels: chatStrings(this.locale), localCompanions: this.localCompanions,
          onLocalCompanion: this.onLocalCompanion, onOpenHomeGroup: (row: HomeGroupRow): void => this.openHomeGroup(row) }).layoutWeight(1)
      }.width('100%').height('100%').visibility(this.mode === 'home-directory' ? Visibility.Visible : Visibility.Hidden)
    }
    if (this.mode !== 'home-directory') {
    Column(){
      if(!this.inCloudConversation()&&this.mode!=='host'){
        if(this.mode==='invite'){this.headerBar({
          title: chatActionStrings(this.locale).invite,
          onBack: ():void=>this.closeInvitation(),
          backEnabled: this.version>=0&&this.services?.invitation.phase!=='joining',
          showCreate: false,
        })}

        else if(this.mode==='create'){this.headerBar({
          title: homeLabels(this.locale).create,
          onBack: ():void=>{this.mode='cloud';this.syncCloudVisibility();},
          backEnabled: true,
          showCreate: false,
        })}

        else{this.headerBar({
          title: this.directoryGroup?.title || this.title || chatStrings(this.locale).groups,
          onBack: (): void => this.closeGroup(),
          backEnabled: true,
          showCreate: !this.directGroup(),
        })}
      }
      if(this.mode==='host-list'){
        Row(){
          Column(){ChatSegmented({labels:this.tabLabels(),selected:this.selectedTabIndex(),disabledIndexes:this.disabledTabs(),onSelect:(index:number):void=>{this.selectTab(index);}})}.layoutWeight(1)
          ChatIconButton({symbol:$r('sys.symbol.arrow_clockwise'),label:chatStrings(this.locale).refresh,onTap:():void=>{if(!this.directory){this.hostSource='';this.sourceChanged();}this.directory?.refresh();}})
        }.width('100%').alignItems(VerticalAlign.Center).padding({left:16,right:8})
      }
      if(this.error){
        UiInlineError({ message: chatErrorText(this.locale,this.error), actionLabel: chatStrings(this.locale).retry,
          onAction: this.directGroup() && (!this.ready || this.pendingHostGroup()) ? (): void => this.retryGroup() : undefined })
      }
      if(!this.ready || this.pendingHostGroup()){
        if(!this.error){LoadingProgress().width(32).height(32)}
      }
      else if(this.mode==='invite'){
        ChatInvitePanel({store:this.services?.invitation??null,initialInput:this.initialInvitation,locale:this.locale,
          inputLabel:chatActionStrings(this.locale).invite,previewLabel:chatActionStrings(this.locale).preview,
          acceptLabel:chatActionStrings(this.locale).join,openLabel:chatStrings(this.locale).groups,retryLabel:chatStrings(this.locale).retry,
          uncertainLabel:chatStrings(this.locale).unknown,onJoined:(id:string):void=>{this.invitationJoined(id);}}).layoutWeight(1)
      }else if(this.mode==='create'){
        ChatGroupCreatePanel({adapter:this.adapter,actors:this.cloudStore?.actors??[],locale:this.locale,onCreated:(id:string,device:string):void=>{this.onGroupSelection(device, id);void this.openHost(id);},onReviewUnknown:():void=>{this.showHostList();}}).layoutWeight(1)
      }else if(this.mode==='host-list'){
        if(this.version>=0&&this.directory?.loading){LoadingProgress().width(32).height(32)}
        if(this.version>=0&&this.directory?.error){UiInlineError({ message: chatErrorText(this.locale,this.directory.error) })}
        Refresh({ refreshing: this.pullRefreshing }) {
        List(){
          ForEach(this.hostRows(), (item: ResourceItem) => {
            ListItem() {
              UiListRow({ label: item.title, detail: conversationPins.time(item.ref.id) ? $r('app.string.link162_pinned') : item.preview || item.subtitle,
                showChevron: true, onRowClick: (): void => { void this.openHost(item.ref.id); } })
            }.bindContextMenu(this.hostPinMenu(item.ref.id), ResponseType.LongPress)
          }, (item: ResourceItem): string => item.ref.id + ':' + conversationPins.time(item.ref.id))
          if(this.directory?.nextCursor){ListItem(){Row(){ChatTextButton({label:chatStrings(this.locale).older,onTap:():void=>{this.directory?.refresh(true);}})}.width('100%').justifyContent(FlexAlign.Center)}}
        }.width('100%').layoutWeight(1).scrollBar(BarState.Off).divider({strokeWidth:0.5,color:$r('app.color.border'),startMargin:16,endMargin:16})
        }
        .onRefreshing((): void => { void this.pullHostRefresh(); }).layoutWeight(1).width('100%')
      }else if(this.mode==='host'){
        ChatResourceWorkspace({ passiveRestore: this.passiveGroupRestore, onRestoredInteraction: this.onRestoredInteraction, keyboardInset: this.conversationKeyboardInset, bottomInset: this.conversationBottomInset,store:this.host,onTask:this.onOwnedTask,locale:this.locale,foreground:this.foreground,
          resolveHostMedia:(device:string,reference:string,thumbnail:boolean):Promise<string>=>this.hostThumbnail(device,reference,thumbnail),
          onHostMedia:(device:string,reference:string,name:string,mime:string):void=>this.openHostMedia(device,reference,name,mime),
          registerPaneBack: (handler: (() => boolean) | undefined): void => { this.hostPaneBack = handler; },
          onBack:():void=>{if(this.directGroup())this.groupHeaderBack();else this.showHostList();},onSettings:(resource:ChatResource):void=>{const name=resource.blocks.find((b:ChatResourceBlock):boolean=>b.primitive==='bot-group-chat')?.data['name'];this.hostName=typeof name==='string'?name:'';this.hostJoinRequestsOpen=false;this.hostJoinPolicyError='';this.getUIContext().getFocusController().clearFocus();this.settingsOpen=true;}}).layoutWeight(1)
      }else if(this.mode==='cloud'){
        ChatWorkspace({ keyboardInset: this.conversationKeyboardInset, bottomInset: this.conversationBottomInset,store:this.cloudStore,locale:this.locale,foreground:this.foreground,localCompanions:this.localCompanions,invitation:this.services?.invitation??null,attachmentPicker:this.picker,
          listLeading:this.cloudTabs, conversationOnly:this.directGroup(),
          passiveRestore: this.passiveGroupRestore, onRestoredInteraction: this.onRestoredInteraction, onRetryOpen: (): void => this.retryGroup(),
          registerPaneBack: (handler: (() => boolean) | undefined): void => { this.cloudPaneBack = handler; },
          onBack:():void=>this.cloudBack(),onLocalCompanion:this.onLocalCompanion,deviceName:this.deviceName,canControlDevice:this.canControlDevice,onOwnedTask:this.onOwnedTask,onMedia:this.onMedia,onSettings:():void=>{this.getUIContext().getFocusController().clearFocus();this.settingsOpen=true;}}).layoutWeight(1)
      }
    }.width('100%').height('100%')
    }
    this.groupSettingsOverlay()
    }.width('100%').height('100%').backgroundColor($r('app.color.bg_page'))
  }
}
