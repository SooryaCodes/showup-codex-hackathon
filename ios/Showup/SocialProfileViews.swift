import SwiftUI
import Supabase
import UIKit

struct SPCrewRecord: Decodable, Identifiable {
    let id: UUID
    let name: String
    let slug: String
}

struct SPCrewMemberRecord: Decodable {
    let crew_id: UUID
    let role: String
}

struct SPCrewInviteRecord: Decodable {
    let code: String
    let expires_at: String
    let revoked_at: String?
    let uses_count: Int
    let max_uses: Int
}

/// Independent route module for Flow 6–8. Route IDs use the design names such as
/// "Crew", "MemberProfile", "Discover", "Paywall", and "Settings".
struct SocialProfileViews: View {
    @Environment(\.showupNativeShell) private var nativeShell
    let screenID: String
    let navigate: (String) -> Void
    let toast: (String) -> Void
    var userEmail: String? = nil
    var onSignOut: (() -> Void)? = nil

    @State private var chatDraft = ""
    @State private var sentMessages: [String] = []
    @State private var pickedTime = "6:30"
    @State private var selectedScope = "Crew"
    @State private var selectedMetric = "Streak"
    @State private var discoverFilter = "All"
    @State private var crewName = "Gym Bros"
    @State private var trainingDays = [true, true, true, true, true, true, false]
    @State private var invited = [true, false, true, false]
    @State private var activityType = "Run"
    @State private var spots = 20
    @State private var paidEntry = false
    @State private var audience = "Public"
    @State private var activityTitle = "Sunday 5K at Marine Drive"
    @State private var activityDate = "Sun 14 Dec"
    @State private var activityTime = "6:00 AM"
    @State private var activityLocation = ""
    @State private var fee = "₹ 149"
    @State private var payPlan = "year"
    @State private var notificationToggles = [true, true, true]
    @State private var pollVote = "6:30 PM"
    @State private var pactSigned = false
    @State private var savedCrew: SPCrewRecord?
    @State private var savedCrewRole: String?
    @State private var crewInviteCode: String?
    @State private var joinCrewCode = ""
    @State private var crewOperationInProgress = false
    @State private var crewStatusMessage = ""

    private var route: String {
        screenID.replacingOccurrences(of: ".dc.html", with: "", options: .caseInsensitive).lowercased()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                routeContent
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 18)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(route == "paywall" ? ShowupStyle.ink : .white)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .preferredColorScheme(.light)
        .task(id: route) { if route == "members" && savedCrew == nil { await loadSavedCrew() } }
    }

    @ViewBuilder private var routeContent: some View {
        switch route {
        case "crew": crew
        case "crewfeed": crewFeed
        case "crewchat": crewChat
        case "sessionplan": sessionPlan
        case "members": members
        case "memberprofile": memberProfile
        case "pact": pact
        case "leaderboard": leaderboard
        case "createcrew": createCrew
        case "discover": discover
        case "activitydetail": activityDetail
        case "hostactivity": hostActivity
        case "profile": profile
        case "paywall": paywall
        case "settings": settings
        default: crew
        }
    }

    @ViewBuilder private var bottomBar: some View {
        if !nativeShell && ["crew", "crewfeed", "members", "leaderboard", "discover", "profile"].contains(route) {
            SPTabBar(active: route == "profile" ? 4 : route == "discover" ? 2 : 3, navigate: navigate)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8)
                .background(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom))
        } else if route == "crewchat" {
            HStack(spacing: 8) {
                SPIconButton(symbol: "plus", label: "Add poll, battle or photo") { toast("Choose poll, battle or photo") }
                TextField("Message the crew or @buddy", text: $chatDraft)
                    .font(ShowupType.body(14)).padding(.horizontal, 16).frame(height: 44)
                    .background(ShowupStyle.surface, in: Capsule()).overlay(Capsule().stroke(ShowupStyle.line))
                Button(action: sendChat) { Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).foregroundStyle(.white).background(ShowupStyle.ink, in: Circle()) }
                    .accessibilityLabel("Send")
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 10)
            .background(.white.shadow(.drop(color: .black.opacity(0.04), radius: 8, y: -3)))
        } else if route == "sessionplan" {
            HStack(spacing: 10) {
                SPAction(title: "Nudge maybes", tone: .outline) { toast("Nudged Nikhil and Arjun") }
                SPAction(title: "Confirm plan") { toast("Plan confirmed"); navigate("Crew") }
            }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "memberprofile" {
            HStack(spacing: 10) {
                SPAction(title: "Nudge", tone: .outline) { toast("Nudged Rahul") }
                SPAction(title: "Challenge to battle", symbol: "bolt.fill") { navigate("Lobby") }
            }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "pact" {
            SPAction(title: pactSigned ? "Pact signed" : "Sign the pact") { pactSigned = true; toast("You signed the crew pact") }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "createcrew" {
            SPAction(title: crewOperationInProgress ? "Creating…" : "Create crew") { Task { await createCrewAndInvite() } }
                .disabled(crewOperationInProgress)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "activitydetail" {
            HStack(spacing: 10) {
                SPAction(title: "Ask host", tone: .outline) { toast("Message sent to Fort Kochi Runners") }
                SPAction(title: "Request to join", symbol: "person.badge.plus") { toast("Request to join sent") }
            }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "hostactivity" {
            SPAction(title: "Publish activity") { toast("Activity published"); navigate("ActivityDetail") }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 10).background(.white)
        } else if route == "paywall" {
            VStack(spacing: 9) {
                Button { toast("Your 7-day \(payPlan == "year" ? "yearly" : "monthly") trial is ready") } label: {
                    Text("Start 7-day free trial").font(ShowupType.body(15, weight: .semibold)).foregroundStyle(ShowupStyle.ink).frame(maxWidth: .infinity).frame(height: 56).background(.white, in: Capsule())
                }
                Text("Then \(payPlan == "year" ? "₹999 per year" : "₹149 per month"). Cancel anytime in Settings.")
                    .font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x8E8E8E)).multilineTextAlignment(.center)
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 12).background(ShowupStyle.ink)
        } else if route == "settings" {
            Button {
                if let onSignOut, userEmail != nil { onSignOut() }
                else { navigate("SignIn") }
            } label: {
                Text(userEmail == nil ? "Sign in" : "Sign out").font(ShowupType.body(14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 50).background(.white, in: Capsule()).overlay(Capsule().stroke(ShowupStyle.line))
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 12).background(.white)
        }
    }

    private var crew: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPPageHeader(overline: savedCrew == nil ? "Crew · 5 members" : "Crew · 1 member", title: savedCrew?.name ?? "Gym Bros", trailing: "person.2.badge.plus", action: { navigate("Members") })
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) { SPText("Tonight · 6:30 PM", 12, .soft); Text("Push day").font(ShowupType.title(24)); SPText("Iron Den, Thrissur", 12, .soft) }
                    Spacer(); HStack(alignment: .firstTextBaseline, spacing: 0) { Text("3").font(ShowupType.title(44)); Text("/5").font(ShowupType.body(15, weight: .semibold)).foregroundStyle(Color(hex: 0x9A9A9A)) }
                }
                Rectangle().fill(Color(hex: 0x2A2A2A)).frame(height: 1)
                VStack(spacing: 8) {
                    ForEach(crewPeople, id: \.name) { person in
                        HStack(spacing: 10) {
                            SPAvatar(person.initial, dark: true)
                            Text(person.name).font(ShowupType.body(14, weight: person.name == "You" ? .semibold : .medium))
                            Spacer()
                            HStack(spacing: 6) { Circle().fill(person.in ? ShowupStyle.violet : Color(hex: 0x555555)).frame(width: 7, height: 7); Text(person.status).font(ShowupType.body(12)).foregroundStyle(person.in ? .white : Color(hex: 0x9A9A9A)) }
                        }
                    }
                }
                HStack(spacing: 8) {
                    SPAction(title: "Nudge 2", tone: .darkOutline) { toast("Nudged Nikhil and Arjun") }
                    SPAction(title: "Start a battle", symbol: "bolt.fill", tone: .light) { navigate("Lobby") }
                }
            }
            .padding(18).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28))
            HStack { Text("Streaks").font(ShowupType.body(16, weight: .semibold)); Spacer(); Button("See all") { navigate("Leaderboard") }.font(ShowupType.body(13, weight: .medium)).foregroundStyle(ShowupStyle.muted) }
            VStack(spacing: 0) {
                ForEach(Array(streaks.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 12) { Text("\(index + 1)").font(ShowupType.body(13)).foregroundStyle(ShowupStyle.muted).frame(width: 18, alignment: .leading); Text(item.0).font(ShowupType.body(14, weight: item.0 == "You" ? .semibold : .medium)); Spacer(); (Text("\(item.1)").font(ShowupType.title(17)) + Text(" days").font(ShowupType.body(12)).foregroundColor(ShowupStyle.muted)) }
                        .frame(height: 44).overlay(alignment: .bottom) { if index < 2 { Rectangle().fill(ShowupStyle.line).frame(height: 1) } }
                }
            }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22)).overlay(alignment: .topTrailing) { Image("icon_flame").resizable().scaledToFit().frame(width: 58, height: 62).offset(x: -10, y: -28) }
            HStack(spacing: 6) { ForEach([("Feed", "CrewFeed"), ("Chat", "CrewChat"), ("Plan", "SessionPlan"), ("Pact", "Pact"), ("Discover", "Discover")], id: \.0) { item in Button(item.0) { navigate(item.1) }.font(ShowupType.body(12, weight: .medium)).padding(.horizontal, 12).frame(height: 36).overlay(Capsule().stroke(ShowupStyle.line)) } }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var crewFeed: some View {
        VStack(spacing: 12) {
            HStack { SPBack { navigate("Crew") }; Spacer(); HStack(spacing: 2) { Text("Feed").foregroundStyle(.white).background(ShowupStyle.ink, in: Capsule()); Button("Chat") { navigate("CrewChat") }; Button("Plan") { navigate("SessionPlan") } }.font(ShowupType.body(12, weight: .semibold)).padding(4).background(ShowupStyle.surface, in: Capsule()); Spacer(); SPIconButton(symbol: "magnifyingglass", label: "Search feed") { toast("Search the crew feed") } }
            Button { toast("Today's Day Card is ready to post") } label: { HStack { Text("Post today's Day Card").font(ShowupType.body(14)).foregroundStyle(ShowupStyle.muted); Spacer(); Image(systemName: "plus").foregroundStyle(.white).frame(width: 36,height: 36).background(ShowupStyle.ink, in: Circle()) }.padding(.leading, 16).padding(6).background(ShowupStyle.surface, in: Capsule()) }
            HStack(spacing: 10) { SPAvatar("N"); VStack(alignment: .leading, spacing: 2) { Text("Nikhil hasn't checked in").font(ShowupType.body(13, weight: .semibold)); SPText("Missed 2 days · usually trains at 7", 11) }; Spacer(); SPAction(title: "Nudge", tone: .smallDark) { toast("Nudged Nikhil") } }.padding(10).overlay(RoundedRectangle(cornerRadius: 20).stroke(ShowupStyle.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            VStack(spacing: 10) {
                HStack(spacing: 10) { SPAvatar("R"); VStack(alignment: .leading) { Text("Rahul").font(ShowupType.body(14, weight: .semibold)); SPText("Pull day · 7:12 AM · camera-counted", 11) }; Spacer(); SPIconButton(symbol: "ellipsis", label: "More options") { toast("More options") } }
                Button { navigate("MemberProfile") } label: {
                    ZStack(alignment: .topLeading) {
                        Image("bg_violet").resizable().scaledToFill()
                        Image("athlete_cutout").resizable().scaledToFit().frame(width: 160, height: 196).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        Text("DAY\n41").font(ShowupType.title(34)).tracking(-1).foregroundStyle(.white).padding(14)
                        Text("12 pull-ups verified").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(12)
                    }.frame(height: 214).clipShape(RoundedRectangle(cornerRadius: 18))
                }
                HStack { Button { toast("You gave Rahul a boost") } label: { Label("4", systemImage: "flame") }; Button { toast("Day Card saved") } label: { Label("2", systemImage: "sparkles") }; Spacer(); SPText("Ameen: beast mode", 11) }.font(ShowupType.body(12, weight: .semibold))
            }.padding(12).overlay(RoundedRectangle(cornerRadius: 24).stroke(ShowupStyle.line))
            Button { navigate("Results") } label: { HStack(spacing: 12) { Image(systemName: "bolt.fill").foregroundStyle(ShowupStyle.violet).frame(width: 44,height: 44).background(Color(hex: 0x1F1F1F), in: RoundedRectangle(cornerRadius: 14)); VStack(alignment: .leading, spacing: 3) { Text("Ameen won last night's battle").font(ShowupType.body(13, weight: .semibold)); Text("Squats · 60s · 51 reps · you came 2nd with 47").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)) }; Spacer(); Image(systemName: "chevron.right") }.padding(14).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 22)) }
        }
    }

    private var crewChat: some View {
        VStack(spacing: 12) {
            SPHeader(title: "Gym Bros", subtitle: "5 members · Buddy is here", back: { navigate("Crew") }, rightSymbol: "person.2") { navigate("Members") }
            Text("Today").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted).frame(maxWidth: .infinity)
            HStack(alignment: .bottom, spacing: 8) { SPAvatar("A"); VStack(alignment: .leading, spacing: 3) { SPText("Ameen", 11); Text("Who's in tonight? Push day.").font(ShowupType.body(14)).padding(11).background(ShowupStyle.surface, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18)) }; Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text("Push at 6:30 or 7?").font(ShowupType.body(14, weight: .semibold)); Spacer(); SPText("Poll · \(pollVote == "6:30 PM" ? "4" : "5") votes", 11) }
                ForEach([("6:30 PM", 3, 0.75), ("7:00 PM", 1, 0.25)], id: \.0) { item in
                    Button { pollVote = item.0 } label: { ZStack(alignment: .leading) { GeometryReader { geo in ShowupStyle.surface.frame(width: geo.size.width * (pollVote == item.0 ? item.2 : item.2)) }; HStack { if pollVote == item.0 { Image(systemName: "checkmark").foregroundStyle(ShowupStyle.violet) }; Text(item.0); Spacer(); Text("\(item.1 + (pollVote == item.0 ? 1 : 0))") }.font(ShowupType.body(13, weight: .semibold)).padding(.horizontal, 13) }.frame(height: 44).clipShape(RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(pollVote == item.0 ? ShowupStyle.ink : ShowupStyle.line, lineWidth: pollVote == item.0 ? 1.5 : 1)) }
                }
            }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            HStack(alignment: .bottom, spacing: 8) { Image("icon_chat").resizable().scaledToFit().frame(width: 30,height: 30); VStack(alignment: .leading, spacing: 3) { SPText("Buddy", 11); Text("Locked 6:30. Soorya, Rahul and Ameen are in. Nikhil and Arjun haven't replied, so I'll nudge them at 5.").font(ShowupType.body(13)).lineSpacing(2).padding(11).foregroundStyle(.white).background(ShowupStyle.ink, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18)) }; Spacer(minLength: 0) }
            Button { navigate("Lobby") } label: { HStack(spacing: 10) { Image(systemName: "bolt.fill").foregroundStyle(ShowupStyle.violet).frame(width: 40,height: 40).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 12)); VStack(alignment: .leading) { Text("Rahul started a battle").font(ShowupType.body(13, weight: .semibold)); SPText("Squats · 60s · 2 waiting", 11) }; Spacer(); Text("Join").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8).background(ShowupStyle.ink, in: Capsule()) }.padding(10).overlay(RoundedRectangle(cornerRadius: 20).stroke(ShowupStyle.line)) }
            Text("In. Bringing the bands.").font(ShowupType.body(14)).foregroundStyle(.white).padding(11).background(ShowupStyle.violet, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18)).frame(maxWidth: .infinity, alignment: .trailing)
            ForEach(Array(sentMessages.enumerated()), id: \.offset) { _, message in Text(message).font(ShowupType.body(14)).foregroundStyle(.white).padding(11).background(ShowupStyle.violet, in: Capsule()).frame(maxWidth: .infinity, alignment: .trailing) }
        }
    }

    private var sessionPlan: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Plan tonight", subtitle: "Gym Bros · Thu 10 Dec", back: { navigate("Crew") })
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 6) { Text("Push day").font(ShowupType.title(20)); (Text(pickedTime).font(ShowupType.title(42)) + Text(" PM").font(ShowupType.body(14))); Label("[YOUR GYM]", systemImage: "mappin.and.ellipse").font(ShowupType.body(12)).foregroundStyle(Color(hex: 0x9A9A9A)) }; Spacer(); VStack(alignment: .trailing, spacing: 8) { SPText("Going", 12); HStack(spacing: -6) { SPAvatar("S", dark: true); SPAvatar("R", dark: true); SPAvatar("A", dark: true) } } }.padding(18).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24))
            Text("Time").font(ShowupType.body(13, weight: .semibold))
            HStack(spacing: 8) { ForEach(["6:00", "6:30", "7:00", "7:30"], id: \.self) { time in Button(time) { pickedTime = time }.font(ShowupType.body(12, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 40).foregroundStyle(pickedTime == time ? .white : ShowupStyle.ink).background(pickedTime == time ? ShowupStyle.ink : .white, in: RoundedRectangle(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(pickedTime == time ? ShowupStyle.ink : ShowupStyle.line)) } }
            VStack(spacing: 0) {
                attendanceRow("In", "3 of 5", ["S": "You", "R": "Rahul", "A": "Ameen"])
                attendanceRow("Maybe", "Replied 2h ago", ["N": "Nikhil"])
                attendanceRow("No reply", "Buddy nudges at 5 PM", ["J": "Arjun"])
            }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            HStack(spacing: 9) { Image(systemName: "car.side").foregroundStyle(ShowupStyle.violet); Text("Ameen can pick up 2 from the college gate at 6:10").font(ShowupType.body(12)); Spacer(); Button("Ask") { toast("Asked Ameen about the ride") }.font(ShowupType.body(12, weight: .semibold)) }.padding(12).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var members: some View {
        VStack(spacing: 12) {
            SPHeader(title: "Members", subtitle: "\(savedCrew?.name ?? "Gym Bros") · \(savedCrew == nil ? "demo crew" : "saved crew")", back: { navigate("Crew") }, rightSymbol: "person.badge.plus") { Task { await copyCrewInvite() } }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "person.2.badge.plus").foregroundStyle(ShowupStyle.violet).frame(width: 38,height: 38).background(.white, in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Invite to \(savedCrew?.name ?? "Gym Bros")").font(ShowupType.body(13, weight: .semibold))
                        SPText(crewInviteCode.map { "Invite code \($0)" } ?? (savedCrewRole == "member" ? "Ask a crew owner for an invite code." : "Sign in to create a real invite code · demo crew"), 11)
                    }
                }
                HStack {
                    Button { Task { await copyCrewInvite() } } label: { Label(crewOperationInProgress ? "Working…" : "Copy code", systemImage: "doc.on.doc") }.disabled(crewOperationInProgress)
                    if let code = crewInviteCode {
                        ShareLink(item: "Join \(savedCrew?.name ?? "my crew") on Showup with invite code \(code)") {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    } else {
                        Button { Task { await copyCrewInvite() } } label: { Label("Share", systemImage: "square.and.arrow.up") }.disabled(crewOperationInProgress)
                    }
                }.font(ShowupType.body(11, weight: .semibold))
            }.padding(14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            VStack(alignment: .leading, spacing: 8) {
                Text("Join a crew").font(ShowupType.body(14, weight: .semibold))
                HStack(spacing: 8) {
                    TextField("Enter invite code", text: $joinCrewCode).textInputAutocapitalization(.characters).autocorrectionDisabled().font(ShowupType.body(14)).padding(.horizontal, 13).frame(height: 44).overlay(RoundedRectangle(cornerRadius: 13).stroke(ShowupStyle.line))
                    Button { Task { await redeemCrewInvite() } } label: { Text(crewOperationInProgress ? "Joining…" : "Join").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(.white).padding(.horizontal, 16).frame(height: 44).background(ShowupStyle.ink, in: Capsule()) }.disabled(crewOperationInProgress)
                }
                Text(crewStatusMessage.isEmpty ? "Sign in to create or join a saved crew. Demo screens remain available." : crewStatusMessage)
                    .font(ShowupType.body(11)).foregroundStyle(crewStatusMessage.isEmpty ? ShowupStyle.muted : ShowupStyle.ink).fixedSize(horizontal: false, vertical: true)
            }.padding(14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            HStack { Text("Today").font(ShowupType.body(16, weight: .semibold)); Spacer(); SPText("3 checked in", 12) }
            VStack(spacing: 0) {
                memberRow("S", "You", "Admin · 23-day streak", "In · 6:30", tappable: false)
                memberRow("R", "Rahul", "41-day streak", "Checked in 7:12 AM") { navigate("MemberProfile") }
                memberRow("A", "Ameen", "17-day streak", "In · 6:30", tappable: false)
                memberRow("N", "Nikhil", "Streak lost 2 days ago", "Maybe", tappable: false)
                memberRow("J", "Arjun", "9-day streak", "No reply", tappable: false)
            }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            Button { navigate("CreateCrew") } label: { Label("Start another crew", systemImage: "arrow.right").font(ShowupType.body(13, weight: .semibold)) }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
        }
    }

    private var memberProfile: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Rahul", subtitle: "Gym Bros · admin", back: { navigate("Members") }, rightSymbol: "ellipsis") { toast("More options") }
            HStack(spacing: 14) { SPAvatar("R", large: true); VStack(alignment: .leading, spacing: 3) { Text("Rahul Menon").font(ShowupType.title(24)); SPText("Bulking · trains mornings · joined Mar", 11) } }
            HStack(spacing: 8) { SPMetric(value: "41", title: "day streak"); SPMetric(value: "96", title: "Day Cards"); SPMetric(value: "7", title: "battles won") }
            VStack(alignment: .leading, spacing: 10) { Text("Head to head").font(ShowupType.body(14, weight: .semibold)); HStack { VStack(alignment: .leading) { Text("You"); Text("2").font(ShowupType.title(24)) }; Spacer(); SPText("5 battles", 11); Spacer(); VStack(alignment: .trailing) { Text("Rahul"); Text("3").font(ShowupType.title(24)) } }; HStack(spacing: 5) { ForEach(0..<5, id: \.self) { i in Capsule().fill(i < 3 ? ShowupStyle.violet : Color(hex: 0xDDDDDD)).frame(height: 5) } }; SPText("Last: push-ups · Rahul 38, you 35 · Tue", 11) }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            VStack(alignment: .leading, spacing: 10) { Text("Weekly split").font(ShowupType.body(14, weight: .semibold)); HStack(spacing: 5) { ForEach(Array([("M","Push"),("T","Pull"),("W","Legs"),("T","Run"),("F","Push"),("S","Pull"),("S","Rest")].enumerated()), id: \.offset) { i, d in VStack(spacing: 6) { SPText(d.0, 10); Text(d.1).font(ShowupType.body(9, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 8).background(i == 3 ? ShowupStyle.violet : ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(i == 3 ? .white : ShowupStyle.ink) } } } }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            VStack(alignment: .leading, spacing: 10) { Text("Recent Day Cards").font(ShowupType.body(14, weight: .semibold)); HStack(spacing: 8) { ForEach([("bg_violet","D41"),("bg_pink","D40"),("athlete_cutout","D39")], id: \.1) { asset, label in Button { navigate("CrewFeed") } label: { ZStack(alignment: .bottomLeading) { Image(asset).resizable().scaledToFill().frame(height: 112).clipped(); Text(label).font(ShowupType.body(10, weight: .semibold)).foregroundStyle(.white).padding(5).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 7)).padding(6) }.clipShape(RoundedRectangle(cornerRadius: 14)) } } } }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
        }
    }

    private var pact: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Crew pact", subtitle: "Week 50 · resets Sun 11:59 PM", back: { navigate("Crew") })
            VStack(alignment: .leading, spacing: 12) { SPText("The rule", 12); Text("4 sessions a week, each.").font(ShowupType.title(28)).fixedSize(horizontal: false, vertical: true); Rectangle().fill(Color(hex: 0x2A2A2A)).frame(height: 1); HStack { VStack(alignment: .leading, spacing: 5) { SPText("The stake", 11); Text("Losers buy the crew shakes").font(ShowupType.body(13, weight: .semibold)) }; Spacer(); Image("icon_shaker").resizable().scaledToFit().frame(width: 70,height: 66) } }.padding(18).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 26))
            HStack(alignment: .firstTextBaseline) { Text("This week").font(ShowupType.body(16, weight: .semibold)); Spacer(); SPText("Only camera-counted sessions count", 10) }
            VStack(spacing: 0) { ForEach(Array(pactPeople.enumerated()), id: \.offset) { _, p in HStack(spacing: 8) { SPAvatar(p.0, violet: p.1 == "You"); Text(p.1).font(ShowupType.body(12, weight: .medium)).frame(width: 48, alignment: .leading); HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in Circle().fill(i < p.2 ? ShowupStyle.violet : Color(hex: 0xD6D6D3)).frame(width: 18,height: 18).overlay { if i < p.2 { Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.white) } } } }; Spacer(); Text(p.2 == 4 ? "Done" : "\(4-p.2) to go").font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted).frame(width: 52, alignment: .trailing) }.frame(height: 50).overlay(alignment: .bottom) { if p.1 != "Arjun" { Rectangle().fill(Color(hex: 0xE3E3E1)).frame(height: 1) } } } }.padding(.horizontal, 12).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            Label("Signed by Rahul, Ameen and Arjun. Needs everyone to start.", systemImage: "checkmark.seal").font(ShowupType.body(11)).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var leaderboard: some View {
        let data = selectedMetric == "Streak" ? (unit: "days", leader: selectedScope == "Kochi" ? "62" : "41", values: selectedScope == "Kochi" ? ["53","38","22","12"] : ["41","29","17","9"], me: "23", place: ["Crew":"2","Kochi":"38","Friends":"3"][selectedScope] ?? "2") : selectedMetric == "Reps" ? (unit: "reps", leader: selectedScope == "Kochi" ? "2140" : "1610", values: selectedScope == "Kochi" ? ["2093","1846","1567","1274"] : ["1610","1420","1205","980"], me: "1388", place: ["Crew":"3","Kochi":"51","Friends":"2"][selectedScope] ?? "3") : (unit: "wins", leader: selectedScope == "Kochi" ? "19" : "7", values: selectedScope == "Kochi" ? ["9","8","5","3"] : ["7","6","4","2"], me: "5", place: ["Crew":"3","Kochi":"44","Friends":"3"][selectedScope] ?? "3")
        let people = selectedScope == "Kochi" ? [("M","Meera K","Kaloor Lifters"),("F","Faiz","Fort Kochi Runners"),("R","Rahul","Gym Bros"),("D","Divya","Edappally Fit")] : selectedScope == "Friends" ? [("R","Rahul","Gym Bros"),("V","Vishnu","college"),("A","Ameen","Gym Bros"),("K","Kiran","college")] : [("R","Rahul","Gym Bros"),("A","Ameen","Gym Bros"),("J","Arjun","Gym Bros"),("N","Nikhil","Gym Bros")]
        let leaderName = selectedScope == "Kochi" ? "Arun S · Kochi Barbell" : "Rahul Menon"
        return VStack(spacing: 12) {
            SPHeader(title: "Leaderboard", subtitle: "Season 1 · week 6", back: { navigate("Crew") }, rightSymbol: "square.and.arrow.up") { toast("Leaderboard ready to share") }
            SPSegmented(values: ["Crew", "Kochi", "Friends"], selection: $selectedScope)
            HStack(spacing: 7) { ForEach(["Streak", "Reps", "Battles"], id: \.self) { item in Button(item) { selectedMetric = item }.font(ShowupType.body(12, weight: .medium)).padding(.horizontal, 13).frame(height: 34).overlay(Capsule().stroke(selectedMetric == item ? ShowupStyle.ink : ShowupStyle.line, lineWidth: selectedMetric == item ? 1.5 : 1)) } }
            VStack(alignment: .leading, spacing: 4) { HStack { VStack(alignment: .leading, spacing: 3) { SPText("1st · \(selectedScope == "Kochi" ? "Kochi" : selectedScope == "Friends" ? "Friends" : "Gym Bros")", 11); Text(leaderName).font(ShowupType.title(18)) }; Spacer(); Image("icon_crown").resizable().scaledToFit().frame(width: 74,height: 70) }; (Text(data.leader).font(ShowupType.title(26)) + Text(" \(data.unit)").font(ShowupType.body(11)).foregroundColor(Color(hex: 0x9A9A9A))) }.padding(16).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24))
            VStack(spacing: 0) { ForEach(Array(people.enumerated()), id: \.offset) { i, person in HStack(spacing: 10) { Text("\(i+2)").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted).frame(width: 17, alignment: .leading); SPAvatar(person.0); VStack(alignment: .leading, spacing: 2) { Text(person.1).font(ShowupType.body(13, weight: .semibold)); SPText(person.2, 10) }.frame(maxWidth: .infinity, alignment: .leading); Text(data.values[i]).font(ShowupType.title(17)) }.frame(height: 56).overlay(alignment: .bottom) { if i < 3 { Rectangle().fill(Color(hex: 0xE3E3E1)).frame(height: 1) } } } }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            HStack(spacing: 10) { Text(data.place).foregroundStyle(ShowupStyle.violet).font(ShowupType.title(16)).frame(width: 18, alignment: .leading); SPAvatar("S", violet: true); VStack(alignment: .leading, spacing: 2) { Text("You").font(ShowupType.body(13, weight: .semibold)); SPText(selectedScope == "Kochi" ? "Top 12% in Kochi" : "Camera-counted only", 10) }.frame(maxWidth: .infinity, alignment: .leading); Text(data.me).font(ShowupType.title(17)) }.padding(12).background(Color(hex: 0xF6F3FF), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xDED6FF)))
        }
    }

    private var createCrew: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Create a crew", subtitle: "Up to 8 people", back: { navigate("Crew") })
            ZStack(alignment: .bottomTrailing) { Image("crew").resizable().scaledToFill().frame(height: 142).frame(maxWidth: .infinity).clipped(); Button { toast("Cover photo options") } label: { Label("Change cover", systemImage: "sparkles").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 11).frame(height: 34).background(.black.opacity(0.78), in: Capsule()).foregroundStyle(.white) }.padding(10) }.clipShape(RoundedRectangle(cornerRadius: 22))
            Text("Crew name").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(Color(hex: 0x3A3A3A))
            TextField("Name your crew", text: $crewName).font(ShowupType.body(14)).padding(.horizontal, 14).frame(height: 44).overlay(RoundedRectangle(cornerRadius: 14).stroke(ShowupStyle.line))
            Text(crewStatusMessage.isEmpty ? "Sign in to save this crew. Demo screens remain available when signed out." : crewStatusMessage)
                .font(ShowupType.body(11)).foregroundStyle(crewStatusMessage.isEmpty ? ShowupStyle.muted : ShowupStyle.ink).fixedSize(horizontal: false, vertical: true)
            Text("Usual training days · 6:30 PM").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(Color(hex: 0x3A3A3A))
            HStack(spacing: 8) { ForEach(Array(["M","T","W","T","F","S","S"].enumerated()), id: \.offset) { i, day in Button(day) { trainingDays[i].toggle() }.font(ShowupType.body(13, weight: .semibold)).frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit).foregroundStyle(trainingDays[i] ? .white : ShowupStyle.ink).background(trainingDays[i] ? ShowupStyle.ink : .white, in: Circle()).overlay(Circle().stroke(trainingDays[i] ? ShowupStyle.ink : ShowupStyle.line)) } }
            HStack { Text("Invite from contacts").font(ShowupType.body(15, weight: .semibold)); Spacer(); SPText("\(invited.filter{$0}.count) invited", 12) }
            VStack(spacing: 0) { ForEach(Array([( "V", "Vishnu", "+91 ••••• 21877"),("K","Kiran","+91 ••••• 44102"),("D","Devika","+91 ••••• 90015"),("M","Midhun","+91 ••••• 63320")].enumerated()), id: \.offset) { i, person in HStack(spacing: 9) { SPAvatar(person.0); VStack(alignment: .leading, spacing: 2) { Text(person.1).font(ShowupType.body(13, weight: .medium)); SPText(person.2, 11) }.frame(maxWidth: .infinity, alignment: .leading); Button(invited[i] ? "Invited" : "Invite") { invited[i].toggle() }.font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 12).frame(height: 34).foregroundStyle(invited[i] ? .white : ShowupStyle.ink).background(invited[i] ? ShowupStyle.ink : .white, in: Capsule()).overlay(Capsule().stroke(ShowupStyle.line)) }.frame(height: 58).overlay(alignment: .bottom) { if i < 3 { Rectangle().fill(Color(hex: 0xE3E3E1)).frame(height: 1) } } } }.padding(.horizontal, 12).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private var discover: some View {
        let filtered = discoverFilter == "All" ? activities : activities.filter { $0.kind == discoverFilter }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) { VStack(alignment: .leading, spacing: 2) { SPText("Near Thrissur · this week", 13); Text("Discover").font(ShowupType.title(30)) }; Spacer(); Button { navigate("HostActivity") } label: { Label("Host", systemImage: "plus").font(ShowupType.body(14, weight: .semibold)).padding(.horizontal, 16).frame(height: 44).foregroundStyle(.white).background(ShowupStyle.ink, in: Capsule()) } }
            HStack(spacing: 8) { ForEach(["All", "Runs", "Combat", "Turf"], id: \.self) { item in Button(item) { discoverFilter = item }.font(ShowupType.body(12, weight: .medium)).padding(.horizontal, 14).frame(height: 36).foregroundStyle(discoverFilter == item ? .white : ShowupStyle.ink).background(discoverFilter == item ? ShowupStyle.ink : .white, in: Capsule()).overlay(Capsule().stroke(discoverFilter == item ? ShowupStyle.ink : ShowupStyle.line)) } }
            VStack(spacing: 0) { ZStack(alignment: .topLeading) { Image("hero").resizable().scaledToFill().frame(height: 150).frame(maxWidth: .infinity).clipped(); Text("Featured").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(.white, in: Capsule()).padding(10) }.clipShape(RoundedRectangle(cornerRadius: 20)); Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [4,4])).foregroundStyle(Color(hex: 0x333333)).frame(height: 1).padding(.horizontal, 8).overlay(alignment: .leading) { Circle().fill(.white).frame(width: 20,height: 20).offset(x: -1) }.overlay(alignment: .trailing) { Circle().fill(.white).frame(width: 20,height: 20).offset(x: 1) }; VStack(alignment: .leading, spacing: 9) { Text("Sunday 5K, Vadakkunnathan loop").font(ShowupType.title(20)); SPText("Sun 14 Dec · 6:00 AM · 1.2 km away", 11); HStack { VStack(alignment: .leading, spacing: 6) { HStack { SPText("18 of 25 going", 11); Spacer(); SPText("7 spots left", 11) }; GeometryReader { geo in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0x2A2A2A)); Capsule().fill(ShowupStyle.violet).frame(width: geo.size.width * 0.72) } }.frame(height: 4) }; Button("Join") { navigate("ActivityDetail") }.font(ShowupType.body(13, weight: .semibold)).padding(.horizontal, 18).frame(height: 40).foregroundStyle(ShowupStyle.ink).background(.white, in: Capsule()) } }.padding(.horizontal, 8).padding(.vertical, 12) }.padding(10).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28))
            HStack { Text("This week").font(ShowupType.body(16, weight: .semibold)); Spacer(); SPText("3 activities", 12) }
            VStack(spacing: 0) { ForEach(filtered) { a in HStack(spacing: 10) { VStack(spacing: 3) { SPText(a.dow, 9); Text(a.day).font(ShowupType.title(17)) }.frame(width: 46,height: 46).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 14)); VStack(alignment: .leading, spacing: 3) { Text(a.name).font(ShowupType.body(13, weight: .semibold)); HStack(spacing: 5) { Circle().fill(a.dot).frame(width: 6,height: 6); SPText(a.meta, 10) } }.frame(maxWidth: .infinity, alignment: .leading); Button("Join") { navigate("ActivityDetail") }.font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 13).frame(height: 34).overlay(Capsule().stroke(ShowupStyle.line)) }.frame(minHeight: 64).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } } }
        }
    }

    private var activityDetail: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Activity", subtitle: "Discover · Kochi", back: { navigate("Discover") }, rightSymbol: "square.and.arrow.up") { toast("Activity ready to share") }
            ZStack(alignment: .bottomLeading) { Image("hero").resizable().scaledToFill().frame(height: 168).clipped(); Label("Run · 5K · all paces", systemImage: "figure.run").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 12).frame(height: 30).background(.white, in: Capsule()).padding(18) }.padding(8).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24)).clipShape(RoundedRectangle(cornerRadius: 24))
            VStack(alignment: .leading, spacing: 8) { Text("Sunday 5K at Marine Drive").font(ShowupType.title(26)).fixedSize(horizontal: false, vertical: true); HStack(spacing: 8) { SPAvatar("F"); (Text("Hosted by ").foregroundColor(Color(hex: 0x3A3A3A)) + Text("Fort Kochi Runners").fontWeight(.semibold).foregroundColor(Color(hex: 0x3A3A3A)) + Text(" · 14 runs hosted").foregroundColor(Color(hex: 0x3A3A3A))).font(ShowupType.body(11)) } }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) { detailMetric("When", "Sun 14 Dec · 6:00 AM"); detailMetric("Entry", "Free"); detailMetric("Spots", "12 of 20 filled", progress: true); detailMetric("Meet at", "[MEETING POINT]") }
            HStack(spacing: 8) { HStack(spacing: -6) { ForEach(["R","M","F","D","+8"], id: \.self) { SPAvatar($0) } }; Text("Rahul + 11 going").font(ShowupType.body(11)); Spacer(); Button("See all") { navigate("MemberProfile") }.font(ShowupType.body(11, weight: .semibold)) }
            ZStack(alignment: .bottomLeading) { SPMapShape().stroke(Color(hex: 0xD6D6D3), lineWidth: 8); SPMapShape().stroke(ShowupStyle.ink, style: StrokeStyle(lineWidth: 2.5, dash: [5,5])).padding(12); Label("Map · [MEETING POINT]", systemImage: "mappin").font(ShowupType.body(11, weight: .semibold)).padding(6).background(.white, in: RoundedRectangle(cornerRadius: 10)).padding(10) }.frame(height: 92).frame(maxWidth: .infinity).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20)).clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }

    private var hostActivity: some View {
        VStack(alignment: .leading, spacing: 12) {
            SPHeader(title: "Host an activity", subtitle: "Public or crew only", back: { navigate("Discover") })
            Text("Type").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(Color(hex: 0x3A3A3A))
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { ForEach(["Run", "Gym session", "Football", "Open mat", "Yoga"], id: \.self) { type in SPChip(type, selected: activityType == type) { activityType = type } } } }
            labeledField("Title", text: $activityTitle, placeholder: "Sunday 5K at Marine Drive")
            HStack(spacing: 8) { labeledField("Date", text: $activityDate, placeholder: "Sun 14 Dec", icon: "calendar"); labeledField("Time", text: $activityTime, placeholder: "6:00 AM", icon: "clock") }
            labeledField("Location", text: $activityLocation, placeholder: "Add a meeting point", icon: "mappin.and.ellipse")
            HStack(spacing: 8) { VStack(alignment: .leading, spacing: 6) { Text("Spots").font(ShowupType.body(12, weight: .semibold)); HStack { Button { spots = max(2, spots - 1) } label: { Text("−").frame(width: 32,height: 32).background(ShowupStyle.surface, in: Circle()) }.accessibilityLabel("Fewer spots"); Spacer(); Text("\(spots)").font(ShowupType.body(14, weight: .semibold)); Spacer(); Button { spots += 1 } label: { Text("+").frame(width: 32,height: 32).background(ShowupStyle.surface, in: Circle()) }.accessibilityLabel("More spots") }.padding(6).frame(height: 44).overlay(RoundedRectangle(cornerRadius: 14).stroke(ShowupStyle.line)) }.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) { Text("Entry").font(ShowupType.body(12, weight: .semibold)); SPSegmented(values: ["Free", "Paid"], selection: Binding(get: { paidEntry ? "Paid" : "Free" }, set: { paidEntry = $0 == "Paid" })) }.frame(maxWidth: .infinity) }
            if paidEntry { labeledField("Fee per person", text: $fee, placeholder: "₹ 149", icon: "indianrupeesign.circle"); SPText("Showup keeps 8% of paid entries. You get paid out every Monday.", 11) }
            Text("Who can join").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(Color(hex: 0x3A3A3A))
            SPSegmented(values: ["Crew only", "Public"], selection: $audience)
        }
    }

    private var profile: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) { SPAvatar("S", violet: true, size: 52); VStack(alignment: .leading, spacing: 3) { Text("Soorya").font(ShowupType.title(26)); SPText("Cutting to 72 kg · Gym Bros", 12) }.frame(maxWidth: .infinity, alignment: .leading); SPIconButton(symbol: "gearshape", label: "Settings") { navigate("Settings") } }
            HStack(spacing: 8) { SPMetric(value: "23", title: "Day streak"); SPMetric(value: "61", title: "Day Cards"); SPMetric(value: "18", title: "Protein days") }
            VStack(alignment: .leading, spacing: 10) { HStack { Text("Weekly split").font(ShowupType.body(15, weight: .semibold)); Spacer(); Button("Edit") { toast("Edit weekly split") }.font(ShowupType.body(12, weight: .semibold)) }; HStack(spacing: 5) { ForEach(Array(weeklySplit.enumerated()), id: \.offset) { _, d in VStack(spacing: 5) { SPText(d.0, 9); Text(d.1).font(ShowupType.body(9, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 8).background(d.2 == "dark" ? ShowupStyle.ink : d.2 == "violet" ? ShowupStyle.violet : ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(d.2 == "light" ? ShowupStyle.ink : .white) } } } }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            VStack(alignment: .leading, spacing: 5) { HStack { VStack(alignment: .leading, spacing: 4) { Text("Showup Pro").font(ShowupType.title(20)); SPText("Reels, every card style, unlimited crews", 11) }; Spacer(); Image("icon_chest").resizable().scaledToFit().frame(width: 82,height: 72) }; HStack { (Text("₹149").font(ShowupType.title(20)) + Text(" / month").font(ShowupType.body(11)).foregroundColor(Color(hex: 0x9A9A9A))); Spacer(); Button("Try 7 days free") { navigate("Paywall") }.font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 13).frame(height: 38).foregroundStyle(ShowupStyle.ink).background(.white, in: Capsule()) } }.padding(16).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24))
            VStack(spacing: 0) { profileRow("Streak history", "23 days", "clock.arrow.circlepath") { navigate("History") }; profileRow("Day Cards", "24 cards", "rectangle.stack") { navigate("Gallery") }; profileRow("What Buddy knows", "Coach tone", "sparkles") { navigate("BuddyMemory") } }
        }
    }

    private var paywall: some View {
        VStack(spacing: 16) {
            HStack { SPIconButton(symbol: "xmark", label: "Close", dark: true) { navigate("Profile") }; Spacer(); Button("Restore") { toast("Purchases restored") }.font(ShowupType.body(13, weight: .medium)).foregroundStyle(Color(hex: 0x9A9A9A)) }
            HStack(alignment: .bottom) { VStack(alignment: .leading, spacing: 6) { SPText("Showup Pro", 13, .soft); Text("Show up harder.").font(ShowupType.title(34)).tracking(-1.1).fixedSize(horizontal: false, vertical: true) }; Spacer(); Image("icon_chest").resizable().scaledToFit().frame(width: 105,height: 92) }.foregroundStyle(.white)
            VStack(spacing: 0) { ForEach(Array(proFeatures.enumerated()), id: \.offset) { i, feature in HStack(spacing: 11) { Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).frame(width: 30,height: 30).background(Color(hex: 0x232323), in: Circle()); VStack(alignment: .leading, spacing: 2) { Text(feature.0).font(ShowupType.body(13, weight: .semibold)); SPText(feature.1, 10, .soft) }; Spacer(minLength: 0) }.frame(minHeight: 54).overlay(alignment: .bottom) { if i < 3 { Rectangle().fill(Color(hex: 0x262626)).frame(height: 1) } } } }.padding(.horizontal, 14).background(Color(hex: 0x151515), in: RoundedRectangle(cornerRadius: 24))
            VStack(spacing: 9) { payPlanRow(id: "year", name: "Yearly", note: "₹83 / month, billed yearly", price: "₹999", save: true); payPlanRow(id: "month", name: "Monthly", note: "Billed every month", price: "₹149", save: false) }
            Spacer(minLength: 6)
        }.foregroundStyle(.white)
    }

    private var settings: some View {
        VStack(spacing: 12) {
            SPHeader(title: "Settings", back: { navigate("Profile") })
            HStack(spacing: 10) { SPAvatar("S", violet: true); VStack(alignment: .leading, spacing: 3) { Text("Soorya").font(ShowupType.body(14, weight: .semibold)); SPText(userEmail ?? "Demo profile · sign in to sync", 11) }.frame(maxWidth: .infinity, alignment: .leading); Text("PRO").font(ShowupType.body(10, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 5).foregroundStyle(.white).background(ShowupStyle.ink, in: Capsule()) }.padding(10).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            settingsGroup("Notifications") { ForEach(Array(["Crew check-ins", "Battle invites", "Buddy nudges"].enumerated()), id: \.offset) { i, label in HStack { Text(label).font(ShowupType.body(13)); Spacer(); Toggle(label, isOn: Binding(get: { notificationToggles[i] }, set: { notificationToggles[i] = $0 })).labelsHidden().tint(ShowupStyle.violet).scaleEffect(0.85, anchor: .trailing) }.frame(height: 46).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } } }
            settingsGroup("Camera and privacy") { settingsRow("Rep counting", value: "On device") { toast("Rep counting happens on device") }; settingsRow("Video", value: "Never uploaded") { toast("Workout video is never uploaded") }; settingsRow("Day Card photos", value: "Crew only") { toast("Photo visibility: Crew only") } }
            settingsGroup("Preferences") { settingsRow("Units", value: "kg · km") { toast("Units: kg · km") }; settingsRow("Buddy memory") { toast("Buddy memory") }; settingsRow("Showup Pro", value: "Active") { navigate("Paywall") } }
        }
    }

    private var bottomSpace: some View { EmptyView() }

    private var crewPeople: [(initial: String, name: String, status: String, in: Bool)] { [("S","You","In",true),("R","Rahul","In",true),("A","Ameen","In",true),("N","Nikhil","No reply",false),("J","Arjun","No reply",false)] }
    private var streaks: [(String, Int)] { [("Rahul",41),("You",23),("Ameen",17)] }
    private var pactPeople: [(String,String,Int)] { [("S","You",3),("R","Rahul",4),("A","Ameen",2),("N","Nikhil",1),("J","Arjun",2)] }
    private var weeklySplit: [(String,String,String)] { [("Mon","Push","dark"),("Tue","Pull","dark"),("Wed","Legs","dark"),("Thu","MMA","light"),("Fri","MMA","light"),("Sat","Run","violet"),("Sun","MMA","light")] }
    private var activities: [SPActivity] { [SPActivity(dow:"FRI",day:"12",name:"Open mat, no-gi",meta:"7:00 PM · 3.4 km · 4 spots",dot:Color(hex:0xD36BFF),kind:"Combat"),SPActivity(dow:"SAT",day:"13",name:"5-a-side turf football",meta:"8:30 PM · 2.1 km · 2 spots",dot:Color(hex:0xFFB23F),kind:"Turf"),SPActivity(dow:"SUN",day:"14",name:"Mobility + core",meta:"7:30 AM · 0.8 km · 9 spots",dot:Color(hex:0x5EA8FF),kind:"Runs")] }
    private var proFeatures: [(String,String)] { [("Every Day Card style","Poster, Sprint, Night and new drops monthly"),("Progress reels","Your Day Cards stitched into a shareable reel"),("Rep Royale ranked","Ranked battles and custom crew challenges"),("Buddy memory","Remembers your lifts, meals and crew")] }

    @MainActor
    private func loadSavedCrew() async {
        do {
            let result = try await ShowupCrewService.loadMyCrew()
            savedCrew = result.crew
            savedCrewRole = result.role
            crewInviteCode = result.inviteCode
            if result.crew == nil, ShowupSupabaseService.isConfigured {
                crewStatusMessage = "Sign in to create or join a saved crew."
            }
        } catch {
            crewStatusMessage = error.localizedDescription
        }
    }

    @MainActor
    private func createCrewAndInvite() async {
        guard !crewOperationInProgress else { return }
        crewOperationInProgress = true
        defer { crewOperationInProgress = false }

        do {
            let created = try await ShowupCrewService.createCrew(named: crewName)
            savedCrew = created
            savedCrewRole = "owner"
            crewStatusMessage = "Your crew is saved. Creating an invite code…"
            do {
                let code = try await ShowupCrewService.inviteCode(for: created.id)
                crewInviteCode = code
                crewStatusMessage = "Crew created · invite code \(code)"
                toast("\(created.name) is ready · code \(code)")
            } catch {
                crewStatusMessage = "Crew saved, but its invite code could not be created. Try Copy code in Members."
                toast(crewStatusMessage)
            }
            navigate("Members")
        } catch {
            crewStatusMessage = error.localizedDescription
            toast(crewStatusMessage)
        }
    }

    @MainActor
    private func redeemCrewInvite() async {
        guard !crewOperationInProgress else { return }
        let code = joinCrewCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.range(of: "^[A-Z0-9]{4,24}$", options: .regularExpression) != nil else {
            crewStatusMessage = "Enter a valid invite code."
            return
        }

        crewOperationInProgress = true
        defer { crewOperationInProgress = false }
        crewStatusMessage = "Joining crew…"
        do {
            let result = try await ShowupCrewService.joinCrew(code: code)
            savedCrew = result
            savedCrewRole = "member"
            crewInviteCode = nil
            joinCrewCode = ""
            crewStatusMessage = "You joined \(result.name)."
            toast(crewStatusMessage)
            navigate("Crew")
        } catch {
            crewStatusMessage = error.localizedDescription
            toast(crewStatusMessage)
        }
    }

    @MainActor
    private func copyCrewInvite() async {
        guard !crewOperationInProgress else { return }
        crewOperationInProgress = true
        defer { crewOperationInProgress = false }
        do {
            if savedCrew == nil { await loadSavedCrew() }
            guard let savedCrew else {
                crewStatusMessage = "Sign in and create a crew before making an invite."
                toast(crewStatusMessage)
                return
            }
            guard savedCrewRole == "owner" || savedCrewRole == "admin" else {
                crewStatusMessage = "Ask a crew owner for an invite code."
                toast(crewStatusMessage)
                return
            }
            let code = try await ShowupCrewService.inviteCode(for: savedCrew.id)
            crewInviteCode = code
            UIPasteboard.general.string = code
            crewStatusMessage = "Invite code copied · \(code)"
            toast(crewStatusMessage)
        } catch {
            crewStatusMessage = error.localizedDescription
            toast(crewStatusMessage)
        }
    }

    private func sendChat() { let text = chatDraft.trimmingCharacters(in: .whitespacesAndNewlines); guard !text.isEmpty else { return }; sentMessages.append(text); chatDraft = "" }
    private func attendanceRow(_ title: String, _ detail: String, _ people: [String:String]) -> some View { VStack(alignment: .leading, spacing: 8) { HStack { HStack(spacing: 6) { Circle().fill(title == "In" ? ShowupStyle.violet : Color(hex: 0x777777)).frame(width: 7,height: 7); Text(title).font(ShowupType.body(12, weight: .semibold)) }; Spacer(); SPText(detail, 10) }; HStack(spacing: 14) { ForEach(Array(people.keys.sorted()), id: \.self) { key in HStack(spacing: 5) { SPAvatar(key, size: 26); Text(people[key] ?? "").font(ShowupType.body(11)) } } } }.padding(.vertical, 10).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } }
    private func memberRow(_ initial: String, _ name: String, _ detail: String, _ status: String, tappable: Bool = true, action: @escaping () -> Void = {}) -> some View { Button(action: action) { HStack(spacing: 10) { SPAvatar(initial, violet: name == "You"); VStack(alignment: .leading, spacing: 2) { Text(name).font(ShowupType.body(13, weight: .semibold)); SPText(detail, 10) }.frame(maxWidth: .infinity, alignment: .leading); HStack(spacing: 5) { Circle().fill(status.hasPrefix("In") || status.hasPrefix("Checked") ? ShowupStyle.violet : Color(hex: 0x777777)).frame(width: 6,height: 6); Text(status).font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted) }; Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(ShowupStyle.muted) }.frame(height: 58).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } }.buttonStyle(.plain).disabled(!tappable) }
    private func detailMetric(_ label: String, _ value: String, progress: Bool = false) -> some View { VStack(alignment: .leading, spacing: 4) { SPText(label, 11); Text(value).font(ShowupType.body(13, weight: .semibold)); if progress { GeometryReader { geo in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0xE3E3E0)); Capsule().fill(ShowupStyle.ink).frame(width: geo.size.width * 0.6) } }.frame(height: 5) } }.frame(maxWidth: .infinity, minHeight: progress ? 78 : 68, alignment: .leading).padding(11).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18)) }
    private func labeledField(_ label: String, text: Binding<String>, placeholder: String, icon: String? = nil) -> some View { VStack(alignment: .leading, spacing: 6) { Text(label).font(ShowupType.body(12, weight: .semibold)).foregroundStyle(Color(hex: 0x3A3A3A)); HStack(spacing: 8) { if let icon { Image(systemName: icon).font(.system(size: 16)).foregroundStyle(ShowupStyle.muted) }; TextField(placeholder, text: text).font(ShowupType.body(13)) }.padding(.horizontal, 13).frame(height: 44).overlay(RoundedRectangle(cornerRadius: 14).stroke(ShowupStyle.line)) }.frame(maxWidth: .infinity) }
    private func profileRow(_ title: String, _ value: String, _ symbol: String, action: @escaping () -> Void) -> some View { Button(action: action) { HStack { Text(title).font(ShowupType.body(13)); Spacer(); Text(value).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted); Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(ShowupStyle.muted) }.frame(height: 48).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } } }
    private func payPlanRow(id: String, name: String, note: String, price: String, save: Bool) -> some View { Button { payPlan = id } label: { HStack(spacing: 10) { Circle().stroke(payPlan == id ? Color.white : Color(hex: 0x555555), lineWidth: payPlan == id ? 6 : 2).frame(width: 20,height: 20); VStack(alignment: .leading, spacing: 3) { Text(name).font(ShowupType.body(13, weight: .semibold)); SPText(note, 10, .soft) }; Spacer(minLength: 2); if save { Text("Save 44%").font(ShowupType.body(10, weight: .semibold)).padding(.horizontal, 8).frame(height: 24).background(ShowupStyle.violet, in: Capsule()) }; Text(price).font(ShowupType.title(17)) }.padding(.horizontal, 13).frame(height: 64).background(payPlan == id ? Color(hex: 0x1C1C1C) : .clear, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(payPlan == id ? .white : Color(hex: 0x2A2A2A), lineWidth: payPlan == id ? 2 : 1)) }.buttonStyle(.plain) }
    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View { VStack(alignment: .leading, spacing: 0) { Text(title).font(ShowupType.body(12, weight: .semibold)).foregroundStyle(ShowupStyle.muted).padding(.bottom, 2); content() } }
    private func settingsRow(_ title: String, value: String? = nil, action: @escaping () -> Void) -> some View { Button(action: action) { HStack { Text(title).font(ShowupType.body(13)); Spacer(); if let value { Text(value).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }; Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(ShowupStyle.muted) }.frame(height: 46).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) } } }
}

/// Convenience route factory for app coordinators that already use string IDs.
@ViewBuilder func socialProfileRoute(screenID: String, navigate: @escaping (String) -> Void, toast: @escaping (String) -> Void) -> some View {
    SocialProfileViews(screenID: screenID, navigate: navigate, toast: toast)
}

private struct SPActivity: Identifiable {
    let dow: String; let day: String; let name: String; let meta: String; let dot: Color; let kind: String
    var id: String { name }
}
private struct SPText: View {
    let value: String; let size: CGFloat; let tone: Tone
    enum Tone { case muted, soft }
    init(_ value: String, _ size: CGFloat, _ tone: Tone = .muted) { self.value = value; self.size = size; self.tone = tone }
    var body: some View { Text(value).font(ShowupType.body(size)).foregroundStyle(tone == .soft ? Color(hex: 0x9A9A9A) : ShowupStyle.muted) }
}
private struct SPAvatar: View {
    let label: String; var dark = false; var violet = false; var large = false; var size: CGFloat = 36
    init(_ label: String, dark: Bool = false, violet: Bool = false, large: Bool = false, size: CGFloat? = nil) { self.label = label; self.dark = dark; self.violet = violet; self.large = large; self.size = size ?? (large ? 58 : 36) }
    var body: some View { Text(label).font(ShowupType.body(large ? 17 : 12, weight: .semibold)).frame(width: size, height: size).foregroundStyle(violet ? .white : dark ? .white : ShowupStyle.ink).background(violet ? ShowupStyle.violet : dark ? Color(hex: 0x1F1F1F) : ShowupStyle.surface, in: Circle()).overlay(Circle().stroke(dark ? Color(hex: 0x333333) : ShowupStyle.line, lineWidth: 1)) }
}
private struct SPIconButton: View {
    let symbol: String; let label: String; var dark = false; let action: () -> Void
    var body: some View { Button(action: action) { Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 44,height: 44).foregroundStyle(dark ? .white : ShowupStyle.ink).background(dark ? Color(hex: 0x1C1C1C) : .white, in: Circle()).overlay(Circle().stroke(dark ? Color(hex: 0x2A2A2A) : ShowupStyle.line)) }.buttonStyle(.plain).accessibilityLabel(label) }
}
private struct SPBack: View { let action: () -> Void; var body: some View { SPIconButton(symbol: "chevron.left", label: "Back", action: action) } }
private struct SPHeader: View {
    let title: String; var subtitle: String? = nil; let back: () -> Void; var rightSymbol: String? = nil; var rightAction: () -> Void = {}
    var body: some View { HStack(spacing: 10) { SPBack(action: back); Spacer(minLength: 0); VStack(spacing: 1) { Text(title).font(ShowupType.body(15, weight: .semibold)); if let subtitle { SPText(subtitle, 11) } }; Spacer(minLength: 0); if let rightSymbol { SPIconButton(symbol: rightSymbol, label: title == "Members" ? "Invite member" : "Options", action: rightAction) } else { Color.clear.frame(width: 44,height: 44) } }.frame(minHeight: 44) }
}
private enum SPButtonTone { case dark, light, outline, darkOutline, smallDark }
private struct SPAction: View {
    let title: String; var symbol: String? = nil; var tone: SPButtonTone = .dark; let action: () -> Void
    var body: some View { Button(action: action) { HStack(spacing: 7) { if let symbol { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)) }; Text(title).lineLimit(1).minimumScaleFactor(0.8) }.font(ShowupType.body(tone == .smallDark ? 12 : 14, weight: .semibold)).frame(maxWidth: tone == .smallDark ? nil : .infinity).frame(height: tone == .smallDark ? 36 : 46).padding(.horizontal, tone == .smallDark ? 13 : 10).foregroundStyle(tone == .light ? ShowupStyle.ink : .white).background(tone == .light ? Color.white : ShowupStyle.ink, in: Capsule()).overlay(Capsule().stroke(tone == .outline ? ShowupStyle.line : tone == .darkOutline ? Color(hex: 0x333333) : .clear)) }.buttonStyle(.plain) }
}
private struct SPPageHeader: View {
    let overline: String; let title: String; var trailing: String? = nil; var action: () -> Void = {}
    var body: some View { HStack { VStack(alignment: .leading, spacing: 2) { SPText(overline, 13); Text(title).font(ShowupType.title(30)).tracking(-0.9) }; Spacer(); if let trailing { SPIconButton(symbol: trailing, label: "Members and invite", action: action) } }.frame(minHeight: 44) }
}
private struct SPTabBar: View {
    let active: Int; let navigate: (String) -> Void
    private let items: [(String,String,String)] = [("house","Today","Main"),("bolt","Royale","RoyaleHub"),("plus","Check in","Camera"),("person.2","Crew","Crew"),("person.crop.circle","Profile","Profile")]
    var body: some View { HStack { ForEach(Array(items.enumerated()), id: \.offset) { i, item in Button { navigate(item.2) } label: { Image(systemName: item.0).font(.system(size: i == 2 ? 19 : 17, weight: .semibold)).frame(width: 48,height: 48).foregroundStyle(i == 2 ? .white : i == active ? ShowupStyle.ink : .white).background(i == 2 ? ShowupStyle.violet : i == active ? .white : .clear, in: Circle()) }.accessibilityLabel(item.1) } }.padding(.horizontal,8).frame(height:64).background(ShowupStyle.ink, in: Capsule()) }
}
private struct SPMetric: View { let value: String; let title: String; var body: some View { VStack(alignment: .leading, spacing: 3) { Text(value).font(ShowupType.title(25)); Text(title).font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted) }.frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).padding(11).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18)) } }
private struct SPChip: View { let title: String; let selected: Bool; let action: () -> Void; init(_ title: String, selected: Bool, action: @escaping () -> Void) { self.title = title; self.selected = selected; self.action = action }; var body: some View { Button(title, action: action).font(ShowupType.body(12, weight: .semibold)).padding(.horizontal, 13).frame(height: 36).foregroundStyle(selected ? .white : ShowupStyle.ink).background(selected ? ShowupStyle.ink : .white, in: Capsule()).overlay(Capsule().stroke(selected ? ShowupStyle.ink : ShowupStyle.line)) } }
private struct SPSegmented: View { let values: [String]; @Binding var selection: String; var body: some View { HStack(spacing: 4) { ForEach(values, id: \.self) { value in Button(value) { selection = value }.font(ShowupType.body(12, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 36).foregroundStyle(selection == value ? .white : ShowupStyle.ink).background(selection == value ? ShowupStyle.ink : .clear, in: RoundedRectangle(cornerRadius: 10)) } }.padding(4).frame(height:44).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 14)) } }
private struct SPMapShape: Shape { func path(in rect: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.72)); p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.42), control1: CGPoint(x: rect.width * 0.2, y: rect.height * 0.55), control2: CGPoint(x: rect.width * 0.4, y: rect.height * 0.28)); return p } }
