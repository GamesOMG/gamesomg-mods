// Defects put in on purpose (run.mjs --plant): each breaks one thing the tests say they check. `red` is the line that must appear.
const ROW = 'GOMGRowText.h', STORE = 'GOMGStore.cpp', PLACES = 'GOMGPlaces.cpp';
export const PLANTS = [
  { name: "1.1.1's row: what doesn't fit beside the name is cut, front first", red: "a row that doesn't say all it must",
    change: { [ROW]: [['\t\t// beside the name: only when all of the words fit', `\t\t{
			FString Ln = Join(What, Dist);
			int32 Cut;
			while (SmallFont(Ln) > SideMax && (Cut = Ln.Find(Sep)) != INDEX_NONE) Ln = Ln.Mid(Cut + FCString::Strlen(Sep));
			L.Side = Ln; L.NameW = Room(Ln);
			return L;
		}
		// beside the name: only when all of the words fit`]] } },
  { name: 'the height goes when the name needs the room', red: 'how far up or down went',
    change: { [ROW]: [['L.Under = bBoth ? What : Join(What, Height);', 'L.Under = What;']] } },
  { name: "an item the game can't name comes out as ?", red: "blank when the game can't give the class",
    change: { [PLACES]: [['return FText::FromString(GOMG_PATHS[PathIndex].English);', 'return FText::FromString(TEXT("?"));']] } },
  { name: 'a pod that needs power says it opens free', red: "a pod that needs power doesn't say how much",
    change: { [PLACES]: [['if (P.Aux0 == 2)\n', 'if (P.Aux0 == 3)\n']] } },
  { name: 'a tape without its name', red: 'a row with no name',
    change: { [PLACES]: [['if (Key == TEXT("tapes")) return PathName(P.Aux1, true);', 'if (Key == TEXT("tapes")) return FText();']] } },
  { name: 'a search only finds words in the row\'s own order', red: "a hard drive isn't found by its words",
    change: { [ROW]: [['for (const FString& W : Words) if (!Text.Contains(W)) return false;\n\t\treturn true;', 'return Text.Contains(Search);']] } },
  { name: "a search knows small letters only from A to Z", red: 'capitals count in Russian',
    change: { [ROW]: [['return FText::FromString(S).ToLower().ToString();', 'return S.ToLower();']] } },
  { name: 'a second death is ignored', red: "a second death doesn't replace the first",
    change: { [STORE]: [['if (!IsPlace(Spot)) return false;\n\t\tW.bDied', 'if (!IsPlace(Spot) || W.bDied) return false;\n\t\tW.bDied']] } },
  { name: 'going back leaves the death', red: "going back doesn't clear the death",
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) return;']] } },
  { name: 'the trip to where you died takes the Return spot', red: 'the old Return spot is lost by the trip to where you died',
    change: { [STORE]: [['if (Trip == ETrip::Death) { ForgetDeath(W); return; }', 'if (Trip == ETrip::Death) ForgetDeath(W);']] } },
  { name: "another world shows this one's death", red: 'a death in one world shows in another',
    change: { [STORE]: [['\t\tW.bDied = true;\n', '\t\tW.bDied = true;\n\t\tfor (auto& P : GWorlds) P.Value.bDied = true;\n']] } },
  { name: 'a death is never written', red: "a death doesn't survive leaving and loading the world",
    change: { [STORE]: [['\t\t\tif (W.bDied)\n', '\t\t\tif (false)\n']] } },
  { name: 'a damaged death counts as one', red: 'a damaged death is taken for one',
    change: { [STORE]: [['FVector Spot, Things;', 'FVector Spot(0, 0, 0), Things;'], ['&& ReadPoint(*D, TEXT("spot"), Spot))', '&& (ReadPoint(*D, TEXT("spot"), Spot) || true))']] } },
  { name: "1.1.1's ticks aren't read", red: "1.1.1's file: ticks",
    change: { [STORE]: [['\t\t\t\tStringSet(*WO, TEXT("found"), W.Found);\n', '']] } },
  { name: 'the file moves to version 3', red: "the file's version moved",
    change: { 'GOMGStore.h': [['FileVersion = 2,', 'FileVersion = 3,']] } },
];

// ── the line in the box (GOMGLine.h, and GOMGClient.cpp's SubmitLine) ──
const LINE = 'GOMGLine.h', CLIENT = 'GOMGClient.cpp';
const line = (name, red, change) => PLANTS.push({ name, red, change });
line("1.2.0's rule: only three numbers, only behind /tp", "two numbers aren't taken for coordinates", { [LINE]: [['if (R.Num >= 2) R.Is = EIs::Numbers;', 'if (bTp && R.Num == 3) R.Is = EIs::Numbers;']] });
line("1.2.0's commas: every one is a gap", 'two numbers are read wrong', { [LINE]: [['if (bMark && IsThousand(S, i)) { ++i; Take(); }', '']] });
line('499,467 is one number', "two numbers aren't taken for coordinates", { [LINE]: [['!IsDigit(S, i - 2) && At(S, i - 2)', 'At(S, i - 2)']] });
line('one number is enough', 'something to look for became a trip', { [LINE]: [['if (R.Num >= 2) R.Is', 'if (R.Num >= 1) R.Is']] });
line('words behind the numbers are passed over', 'something to look for became a trip', { [LINE]: [['bCommas, R.V[R.Num])) return R;', 'bCommas, R.V[R.Num])) break;']] });
line('two lines of a list are a pair', 'something to look for became a trip', { [LINE]: [["&& (bTp || R.Num == 0)", '']] });
line("the game's own label isn't skipped", "two numbers aren't taken for coordinates", { [LINE]: [["if (S[i] == TEXT(':')) return", "if (S[i] == TEXT('#')) return"]] });
line('only English digits', "two numbers aren't taken for coordinates", { [LINE]: [['C >= 0x06F0 && C <= 0x06F9', 'false']] });
line('a dot is always a decimal point', 'two numbers are read wrong', { [LINE]: [['bool bDots = !bTp,', 'bool bDots = false,']] });
line('a dot is always a thousand', 'three numbers are read wrong', { [LINE]: [['bool bDots = !bTp,', 'bool bDots = true,']] });
line("a /tp line that can't be read is searched for", "a /tp line that can't be read passes", { [LINE]: [['R.Is = EIs::Wrong; }', '}']] });
line('metres are rounded, not cut off', "a place isn't found by the numbers the game prints", { [LINE]: [['(int64)((Cm - .5) / 100.0) == Metres || (int64)((Cm + .5) / 100.0) == Metres', '(int64)std::floor(Cm / 100.0 + .5) == Metres']] });
line('a place on the edge of a metre is known by one number only', "a place isn't found by the numbers the game prints", { [LINE]: [['(int64)((Cm - .5) / 100.0) == Metres || (int64)((Cm + .5) / 100.0) == Metres', '(int64)(Cm / 100.0) == Metres']] });
line('a place without a landing is gone to', "a place without a landing isn't looked for from the sky", { [LINE]: [[' && !GOMGPlaces::HasNoLanding(i)) Out', ') Out']] });
line('of two on top of each other the lower one', 'the wrong one, or nothing said', { [LINE]: [['if (Z > GOMGPlaces', 'if (Z < GOMGPlaces']] });
line('of two on top of each other, and not a word', 'the wrong one, or nothing said', { [LINE]: [['Low > 500.0', 'Low > 5e9']] });
line('no height is height 0', "two numbers without a height don't look for the ground from the sky", { [LINE]: [['T.bSky = R.bSky || R.Num == 2;', 'T.bSky = R.bSky;']] });
line('nobody says there was no height', 'nobody says that no height was given', { [CLIENT]: [['FText::FromString(Near.IsEmpty() ? T.Label : Near), T.After);', 'FText::FromString(Near.IsEmpty() ? T.Label : Near));']] });
line("a place's two numbers go to the ground above it", "a place's two numbers don't go to its checked landing", { [CLIENT]: [['bHint ? &Hint : nullptr, GOMGServer::FlagsFor(Index)', 'nullptr, GOMGServer::FlagsFor(Index) | GOMGFlags::FromSky']] });
line('the request forgets to look from the sky', "two numbers without a height don't look for the ground from the sky", { [CLIENT]: [['(T.bSky ? GOMGFlags::FromSky : 0)', '0']] });

// ── the doggos (doggo_tests.cpp) ──
const DOG = 'GOMGDoggos.cpp', DOGME = 'GOMGDoggosClient.cpp', WORDS = 'GOMGDoggoText.h', NET = 'GOMGDoggoRCO.cpp', PANEL = 'SGOMGPanel.cpp';
const doggo = (name, red, change) => PLANTS.push({ suite: 'doggos', name, red, change });
// the list
doggo('a wild doggo is listed', 'a wild doggo is in the list', { [DOG]: [['!C->IsAliveAndWell() || !C->IsTamed()) continue;', '!C->IsAliveAndWell()) continue;']] });
doggo('a dead doggo is listed', 'a dead doggo is in the list', { [DOG]: [['!IsDoggo(C) || !C->IsAliveAndWell() || !C->IsTamed()) continue;', '!IsDoggo(C) || !C->IsTamed()) continue;']] });
doggo('any tame animal counts as a doggo', 'another animal is in the list', { [DOG]: [['if (K->GetFName() == Doggo) return true;\n\t\treturn false;', 'if (K->GetFName() == Doggo) return true;\n\t\treturn true;']] });
doggo("one without a name shows the game's leftover word", "a doggo without a name shows the game's leftover word", { [DOG]: [['return Name.Equals(Leftover) ? FString() : Name;', 'return Name;']] });
doggo('of two by one name the first comes', 'of two by one name, the wrong one came', { [DOG]: [['IsDoggo(C) && C->GetName() == Id)', 'IsDoggo(C) && (C->GetName() == Id || NameGiven(C) == TEXT("Rex")))']] });
doggo('not nearest first', "the list isn't nearest first", { [WORDS]: [['if (bMe) Out.StableSort(', 'if (false) Out.StableSort(']] });
doggo("a doggo's search knows small letters only from A to Z", "capitals count in a doggo's Russian name", { [WORDS]: [['return GOMGRows::Lower(NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At));', 'return (NameOf(D) + TEXT(" ") + Kind() + TEXT(" ") + Heading() + TEXT(" ") + RegionAt(D.At)).ToLower();']] });
doggo("a doggo's search takes only words in the row's order", "a doggo isn't found by its name and region together", { [WORDS]: [['GOMGRows::Matches(SearchText(L[i]), Filter)', 'SearchText(L[i]).Contains(Filter)']] });
doggo('a heading with nothing under it', 'a heading over no doggos', { [PANEL]: [['\tfor (int32 i : GOMGDoggoText::Order(Dogs, Filter, Me, bMe))\n\t{\n\t\tif (!bAny)', '\tHead(*GOMGDoggoText::Heading()); bAny = true;\n\tfor (int32 i : GOMGDoggoText::Order(Dogs, Filter, Me, bMe))\n\t{\n\t\tif (!bAny)']] });
doggo('the whole list in one message', 'a list message too big for the network', { [DOG]: [['AtOnce = 50;', 'AtOnce = 5000;']] });
doggo('the second part of a long list replaces the first', 'of many doggos some got lost on the way', { [DOGME]: [['if (bFirst) GComing.Reset();', 'GComing.Reset();']] });
doggo('doggos among the map places too', 'a doggo among the map places, in Nearest or in Found', { [PANEL]: [['\t// Nearest, on top: the nearest places on the layers ticked on\n', '\tfor (const FGOMGDoggo& D : GOMGDoggos::List()) Add(FGOMGRow::EKind::Doggo, INDEX_NONE, 0, false, TEXT("dog:") + D.Id)->Doggo = D.Id;\n']] });
// the row and the words
doggo('the heading stays English', "the heading isn't in the game's language", { [WORDS]: [['return One.Equals(TEXT("Lizard Doggo")) ? FString(TEXT("Doggos")) : One;', 'return TEXT("Doggos");']] });
doggo('the row forgets the button', "a doggo's row runs into its button", { [WORDS]: [['LeadW + BringW + BringGap, false, NameFont', 'LeadW, false, NameFont']] });
doggo('the row without its region', "a doggo's row without its region", { [WORDS]: [['GOMGRows::Lay(NameOf(D), RegionAt(D.At), true,', 'GOMGRows::Lay(NameOf(D), FString(), true,']] });
// what a click does
doggo("a click on a doggo's row takes you somewhere", "a click on a doggo's row takes YOU somewhere", { [PANEL]: [
  ['if (Row->Kind == FGOMGRow::EKind::Doggo) { RebuildPrompts(); return; }   // no trip', 'if (Row->Kind == FGOMGRow::EKind::Doggo) { Go(Row); return; }   // no trip'],
  ["\telse if (Row->Kind != FGOMGRow::EKind::Spot) return;   // a doggo's row takes you nowhere\n", ''],
  ['R->Kind = FGOMGRow::EKind::Doggo; R->Doggo', 'R->Kind = FGOMGRow::EKind::Doggo; R->Index = 0; R->Doggo']] });
doggo("a click on a doggo's row brings it", 'a click on its row', { [PANEL]: [['if (Row->Kind == FGOMGRow::EKind::Doggo) { RebuildPrompts(); return; }', 'if (Row->Kind == FGOMGRow::EKind::Doggo) { BringDoggo(Row); return; }']] });
doggo("a line in the box leaves last time's ring", 'a line in the box and a ring on a doggo: which one is Enter for?', { [PANEL]: [['\tFocusKey.Reset();   // Enter is for the line: the ring of last time would say otherwise\n', '']] });
doggo('the line in the box wins over the row', 'Enter on a doggo with a line in the box goes somewhere else', { [PANEL]: [['\tconst TSharedPtr<FGOMGRow> F = Focused();\n\tif (!F.IsValid())\n\t{\n\t\tconst FString Text = Search->GetText().ToString();\n', '\tconst FString Text = Search->GetText().ToString();\n\tconst TSharedPtr<FGOMGRow> F = Focused();\n\tif (!F.IsValid() || GOMGClient::IsLine(Text))\n\t{\n']] });
doggo('Enter does nothing on it', "Enter on a doggo's row doesn't bring it", { [PANEL]: [['\telse if (F->Kind == FGOMGRow::EKind::Doggo) BringDoggo(F);\n', '']] });
doggo('the arrows pass it by', "the arrows don't reach a doggo's row", { [PANEL]: [['return K != FGOMGRow::EKind::Head && K != FGOMGRow::EKind::Note;', 'return K != FGOMGRow::EKind::Head && K != FGOMGRow::EKind::Note && K != FGOMGRow::EKind::Doggo;']] });
// every refusal, taken out one at a time
doggo("you're dead and it comes", "you're dead", { [DOG]: [['if (!Body || !Body->IsAliveAndWell() || Body->IsRagdolled())', 'if (!Body || Body->IsRagdolled())']] });
doggo("you're knocked over and it comes", "you're knocked over", { [DOG]: [['!Body->IsAliveAndWell() || Body->IsRagdolled())', '!Body->IsAliveAndWell())']] });
doggo("you're driving and it comes", "you're driving", { [DOG]: [['\t\tif (Body->IsDrivingVehicle()) return EGOMGBring::YouInVehicle;\n', '']] });
doggo('your pawn is a vehicle and that says you are dead', 'your pawn is a vehicle', { [DOG]: [['if (Cast<AFGDriveablePawn>(Pawn)) return EGOMGBring::YouInVehicle;', '']] });
doggo("you're falling and it comes", "you're falling", { [DOG]: [['if (Move->IsFalling() || Move->IsFlying())', 'if (Move->IsFlying())'], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsFalling() ?']] });
doggo("you're flying and it comes", "you're flying", { [DOG]: [['if (Move->IsFalling() || Move->IsFlying())', 'if (Move->IsFalling())'], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsFlying() ?']] });
doggo("you're swimming and it comes", "you're swimming", { [DOG]: [['if (Move->IsSwimming()) return EGOMGBring::YouSwimming;', ''], ['return Move->IsMovingOnGround() ?', 'return Move->IsMovingOnGround() || Move->IsSwimming() ?']] });
doggo("you're on a ladder and it comes", "you're on a ladder", { [DOG]: [['return Move->IsMovingOnGround() ? EGOMGBring::Here : EGOMGBring::YouNotStanding;', 'return EGOMGBring::Here;']] });
doggo('a dead one is moved', "it's dead", { [DOG]: [['!Doggo->IsAliveAndWell() ? EGOMGBring::ItsDead : !Doggo->IsTamed()', '!Doggo->IsTamed()']] });
doggo('one gone wild is moved', "it's wild again", { [DOG]: [[': !Doggo->IsTamed() ? EGOMGBring::ItsWild', '']] });
doggo('one that is gone: nothing is said', "it's gone", { [DOG]: [['if (!Doggo) { SendList(Rco); Answer(Rco, RequestId, EGOMGBring::ItsGone, FVector::ZeroVector); return; }', 'if (!Doggo) return;']] });
doggo('one that is knocked over is moved', "it's knocked over", { [DOG]: [[': Doggo->IsRagdolled() ? EGOMGBring::ItsDown', '']] });
doggo('one in other hands is moved', 'another player has it in hand', { [DOG]: [[': InOtherHands(W, Doggo, PC) ? EGOMGBring::ItsHandled : EGOMGBring::Here;', ': EGOMGBring::Here;']] });
doggo('a player far away keeps it for ever', 'a player far away keeps it from coming', { [DOG]: [['&& FVector::Dist(Ch->GetActorLocation(), Doggo->GetActorLocation()) < 500.0', '']] });
doggo('your window is open and it comes', "one of the game's windows is open", { [DOGME]: [['if (You->IsInteractWidgetOpen())', 'if (false)']] });
doggo('guests are off and a guest brings one', 'guests off', { [NET]: [['if (!FGamesOMGTeleportModule::AllowGuests() &&', 'if (false &&']] });
doggo('guests are off and the host is refused too', "guests are off and the host can't bring one either", { [NET]: [['&& !GetOwnerPlayerController()->IsLocalController())', ')']] });
doggo("the game refuses and it's called moved", 'the game refuses', { [DOG]: [['if (!Doggo->TeleportTo(Middle, Face, false, false)) return false;', 'Doggo->TeleportTo(Middle, Face, false, false);']] });
// no room beside you
doggo('no look whether there is space for it', 'no room beside you', { [DOG]: [['if (W->OverlapBlockingTestByChannel(', 'if (false && W->OverlapBlockingTestByChannel(']] });
doggo('behind a wall is fine', 'no room beside you', { [DOG]: [['if (W->LineTraceSingleByChannel(Hit, You->GetPawnViewLocation(), Seen, ECC_Visibility, Ignoring())\n\t\t\t\t|| Solid(You->GetActorLocation(), Middle, Hit))', 'if (false)']] });
doggo('behind glass is fine', 'in sight, and behind something solid', { [DOG]: [['|| Solid(You->GetActorLocation(), Middle, Hit))', ')']] });
doggo('out of sight is fine', 'nothing solid, and out of sight', { [DOG]: [['if (W->LineTraceSingleByChannel(Hit, You->GetPawnViewLocation(), Seen, ECC_Visibility, Ignoring())\n\t\t\t\t|| Solid(', 'if (Solid(']] });
doggo('no look for an edge', 'put one step from an edge', { [DOG]: [['if (NearEdge(At)) { ++Edge; return false; }', '']] });
doggo('a level below or above is fine', 'the ground 1.2 m down all round', { [DOG]: [['constexpr double SameLevel = 100.0;', 'constexpr double SameLevel = 250.0;']] });
doggo('the game says falling, so you are', 'standing there after a load counts as being in the air', { [DOG]: [['return OnAFloor(PC->GetWorld(), Body) ? EGOMGBring::Here : EGOMGBring::YouInAir;', 'return EGOMGBring::YouInAir;']] });
doggo('landing counts as standing', "you're about to land", { [DOG]: [['\t\tif (FVector::Dist(Body->GetCharacterMovement()->Velocity, FVector::ZeroVector) > 50.0) return false;\n', '']] });
doggo('a rock face is floor', 'a rock face', { [DOG]: [['if (Hit.ImpactNormal.Z < FlatEnoughZ) { ++Steep; return false; }', '']] });
doggo('a conveyor belt is floor', 'conveyor belts all round', { [DOG]: [['|| Cast<AFGBuildableConveyorBase>(Hit.GetActor())', '']] });
doggo("a truck's roof is floor", "on a truck's roof", { [DOG]: [['if (Cast<APawn>(Hit.GetActor()) || ', 'if (']] });
doggo("the sleeping doggo's own collision is asked", "the button doesn't bring it", { [DOG]: [
  ['\t\t\tconst UCapsuleComponent* Cap = You->GetCapsuleComponent();\n\t\t\treturn W->LineTrace', '\t\t\tconst UCapsuleComponent* Cap = Doggo->GetCapsuleComponent();\n\t\t\treturn W->LineTrace']] });
doggo('a tool in your hand is a wall', 'a tool in your hand', { [DOG]: [['for (const AActor* A : Worn) P.AddIgnoredActor(A);', '']] });
doggo('16 m off will do', 'not 1.5 to 4 m from you', { [DOG]: [['{ 200.0, 250.0, 300.0, 150.0, 350.0, 400.0 }', '{ 200.0, 250.0, 300.0, 150.0, 350.0, 400.0, 900.0, 1600.0 }']] });
// the move
doggo('it keeps the speed it had', 'a falling doggo keeps its speed', { [DOG]: [['\t\tMove->StopMovementImmediately();\n\t\tconst bool bAsleep', '\t\tconst bool bAsleep'], ['\t\tMove->StopMovementImmediately();\n\t\t// on its feet', '\t\t// on its feet'], ['Move->SetMovementMode(bAsleep ? MOVE_None : MOVE_Walking);', '']] });
doggo("it's put down with a little fall", 'pays for an old one', { [DOG]: [['Move->SetMovementMode(bAsleep ? MOVE_None : MOVE_Walking);', '']] });
doggo('it goes on with its walk', 'it goes on with its old walk', { [DOG]: [['if (AController* Mind = Doggo->GetController()) Mind->StopMovement();', '']] });
doggo('on a slope it goes into the ground', "on a slope it's put into the ground", { [DOG]: [['H + RestsAt + R * (1.0 / Hit.ImpactNormal.Z - 1.0)', 'H + RestsAt']] });
// after it
doggo('it dies after the move and nobody looks', "it died after the move and you're told it's here", { [DOG]: [['const EGOMGBring Result = !bAlive ? EGOMGBring::Died\n\t\t\t\t: ', 'const EGOMGBring Result = ']] });
doggo('"is here" at once', '"is here" before anybody looked again', { [DOG]: [['constexpr double LookAgain = 1.0;', 'constexpr double LookAgain = 0.0;']] });
doggo('it strays and nobody looks', "it's 30 m off and you're told it's here", { [DOG]: [['FVector::Dist2D(Now, M.Put) > GOMGDoggoText::Beside || FMath::Abs(Now.Z - M.Put.Z) > 300.0 ? EGOMGBring::Strayed : EGOMGBring::Here', 'EGOMGBring::Here']] });
doggo('the answer comes while it is still falling', 'over an edge', { [DOG]: [['constexpr double LandBy = 5.0;', 'constexpr double LandBy = 0.0;']] });
// other players, versions and worlds
doggo('a guest on 1.2 is sent the doggo object', "a guest whose game doesn't know the doggo object is sent one", { [DOG]: [['.Compare(FVersion(KnowsDoggos[0], KnowsDoggos[1], KnowsDoggos[2])) < 0) continue;', '.Compare(FVersion(1, 0, 0)) < 0) continue;']] });
doggo('the game hands the doggo object to everybody', 'the game may hand the doggo object to everybody by itself', { 'GOMGDoggoRCO.h': [['const override { return false; }', 'const override { return true; }']] });
doggo('two at once', 'two at once', { [NET]: [['if (T - LastBringTime < 0.4)', 'if (false)']], [DOG]: [['if (M.Rco.Get() == Rco || M.Id == Id)', 'if (M.Id == Id)']] });
doggo('two players pull at one doggo', 'two players pull at one doggo', { [DOG]: [['if (M.Rco.Get() == Rco || M.Id == Id)', 'if (M.Rco.Get() == Rco)']] });
doggo("the last world's answer is shown in this one", 'another world, and a word about the last one', { [DOGME]: [['if (RequestId != GBringing.Id) return;', '']] });
doggo("the last world's doggos are listed in this one", "another world still lists the last one's doggos", { [DOGME]: [['\t\tGList.Reset();\n\t\tGComing.Reset();\n\t\tGBringing', '\t\tGBringing']] });
doggo('a doggo in places.json', 'something about a doggo is in places.json', { [DOGME]: [['\t\tGBringing.Id = GNextBring++;\n', '\t\tGBringing.Id = GNextBring++;\n\t\tGOMGStore::SetNote(GOMGClient::World(), D->Id, Name);\n']] });
doggo('no answer, and the button stays off', 'no answer, and it waits for ever', { [DOGME]: [['constexpr double GiveUp = 20.0;', 'constexpr double GiveUp = 1e9;']] });
