"
I exemplify the check of GtRrProcessRegistry for methods that create processes or promises without registering them, see GtRrProcessRegistry class>>#unregisteredProcessCreators.
My fixtures answer method sources, parsed and analysed but never compiled, so that the check of the real packages does not report them.
"
Class {
	#name : #GtRrProcessRegistryCheckerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> asAsyncPromiseRegisteredSource [
	^'asAsyncPromiseRegistered
	^GtRrProcessRegistry registerPromise: [] asAsyncPromise'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> asAsyncPromiseUnregisteredSource [
	^'asAsyncPromiseUnregistered
	^[] asAsyncPromise'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> assignmentInArgumentSource [
	^'assignmentInArgument
	| process |
	GtRrProcessRegistry registerProcess: (process := [] newProcess).
	^process'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> awaitRegisteredSource [
	^'awaitRegistered
	^GtRrProcessRegistry registerPromise: [] asAsyncFuture await'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> awaitUnregisteredSource [
	^'awaitUnregistered
	^[] asAsyncFuture await'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> awaitWithArgumentRegisteredSource [
	^'awaitWithArgumentRegistered
	^GtRrProcessRegistry registerPromise: ([] asAsyncFuture await: AsyncFutureExecutionConfiguration default)'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> awaitWithArgumentUnregisteredSource [
	^'awaitWithArgumentUnregistered
	^[] asAsyncFuture await: AsyncFutureExecutionConfiguration default'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> bareForkSource [
	^'bareFork
	^[] fork'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> cascadeRegisteredSource [
	^'cascadeRegistered
	^GtRrProcessRegistry registerProcess: ([] newProcess priority: 30; yourself)'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> cascadeResumedBeforeRegisteringSource [
	^'cascadeResumedBeforeRegistering
	^GtRrProcessRegistry registerProcess: ([] newProcess resume; yourself)'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> cascadeUnregisteredSource [
	^'cascadeUnregistered
	^[] newProcess priority: 30; yourself'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> chainedAssignmentSource [
	^'chainedAssignment
	| first second |
	first := second := [] newProcess.
	GtRrProcessRegistry registerProcess: first.
	^second'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> coreRemoteRunnerPackagesAreClean [
	"The core packages create no process or promise without registering it. Packages added by customers aren't checked here"
	<gtExample>
	<return: #Array>
	| findings |
	findings := GtRrProcessRegistry
				unregisteredProcessCreatorsIn: GtRrProcessRegistry remoteRunnerPackageNames.
	self assert: findings isEmpty.
	^findings asArray
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> examplesAndRegistryMethodsAreSkipped [
	"Methods with the <gtExample> pragma and the methods of GtRrProcessRegistry, which implement the helpers, are not reported, though these two create unregistered processes"
	<gtExample>
	<return: #Array>
	| methods findings |
	methods :=
			{GtRrProcessRegistryExamples >> #suspendedWaiterLeavesMutexHeld.
			GtRrProcessRegistry >> #run:for:reportingTo:ifDone:ifTimedOut:}.
	self
		assert: (methods allSatisfy: 
					[:each |
					(GtRrProcessRegistry unregisteredCreationNodesIn: each ast) notEmpty]).
	findings := GtRrProcessRegistry
				unregisteredProcessCreatorsInMethods: methods.
	self assert: findings isEmpty.
	^findings asArray
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> exemptedForkSource [
	^'exemptedFork
	<gtRrUnregisteredProcess>
	^[] fork'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> exemptionPragmaSuppressesFindings [
	"A method with the <gtRrUnregisteredProcess> pragma isn't reported, though it forks a process"
	<gtExample>
	<return: #Array>
	| findings |
	findings := GtRrProcessRegistry unregisteredProcessCreatorsInMethodNodes: 
					{RBParser parseMethod: self exemptedForkSource}.
	self assert: findings isEmpty.
	self
		assert: (GtRrProcessRegistry unregisteredProcessCreatorsInMethodNodes: 
					{RBParser parseMethod: self bareForkSource})
				size
		equals: 1.
	^findings asArray
]

{ #category : #accessing }
GtRrProcessRegistryCheckerExamples >> fixtureFindings [
	^GtRrProcessRegistry
		unregisteredProcessCreatorsInMethodNodes: (
			{self bareForkSource.
			self forkAtNamedSource.
			self forkAtSource.
			self forkNamedSource.
			self onForkSource.
			self forkRegisteredDirectlySource.
			self registryHelperSource.
			self newProcessRegisteredDirectlySource.
			self newProcessRegisteredViaTemporarySource.
			self newProcessWithRegisteredSource.
			self newProcessUnregisteredSource.
			self awaitRegisteredSource.
			self awaitUnregisteredSource.
			self awaitWithArgumentRegisteredSource.
			self awaitWithArgumentUnregisteredSource.
			self asAsyncPromiseRegisteredSource.
			self asAsyncPromiseUnregisteredSource.
			self promiseRegisteredViaTemporarySource.
			self promiseAssignmentInArgumentSource.
			self twoProcessesOneRegisteredSource.
			self cascadeRegisteredSource.
			self cascadeUnregisteredSource.
			self cascadeResumedBeforeRegisteringSource.
			self promiseCascadeRegisteredSource.
			self promiseCascadeOnFutureSource.
			self assignmentInArgumentSource.
			self chainedAssignmentSource.
			self nestedBlockRegisteredSource.
			self nestedBlockUnregisteredSource}
					collect: [:each | RBParser parseMethod: each])
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> fixtureFindingsAreTheUnregisteredSites [
	"Only the forks and the unregistered creations of the fixture sources are reported, each offending send once, with their selectors. The registry helper and the creations passed to a registration, directly, through temporaries, assignments or a cascade on them ending with #yourself, are not, unless the cascade resumes the process before registering it.
	In `registerPromise: ([] asAsyncFuture await; yourself)` the cascade is on the future, so the future is registered, not the promise"
	<gtExample>
	<return: #Array>
	| findings selectorsByMethod |
	findings := self fixtureFindings.
	selectorsByMethod := Dictionary new.
	findings
		do: [:each | selectorsByMethod at: each methodNode selector put: each selectors].
	self assert: findings size equals: selectorsByMethod size.
	self assert: selectorsByMethod
		equals: 
			{#bareFork -> #(#fork).
			#forkAtNamed -> #(#forkAt:named:).
			#forkAt -> #(#forkAt:).
			#forkNamed -> #(#forkNamed:).
			#onFork -> #(#on:fork:).
			#forkRegisteredDirectly -> #(#fork).
			#newProcessUnregistered -> #(#newProcess).
			#awaitUnregistered -> #(#await).
			#awaitWithArgumentUnregistered -> #(#await:).
			#asAsyncPromiseUnregistered -> #(#asAsyncPromise).
			#twoProcessesOneRegistered -> #(#newProcess).
			#cascadeUnregistered -> #(#newProcess).
			#cascadeResumedBeforeRegistering -> #(#newProcess).
			#promiseCascadeOnFuture -> #(#await).
			#nestedBlockUnregistered -> #(#newProcess)}
					asDictionary.
	^findings asArray
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> forkAtNamedSource [
	^'forkAtNamed
	^[] forkAt: Processor userBackgroundPriority named: ''fixture'''
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> forkAtSource [
	^'forkAt
	^[] forkAt: Processor userBackgroundPriority'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> forkNamedSource [
	^'forkNamed
	^[] forkNamed: ''fixture'''
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> forkRegisteredDirectlySource [
	^'forkRegisteredDirectly
	^GtRrProcessRegistry registerProcess: [] fork'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> nestedBlockRegisteredSource [
	^'nestedBlockRegistered
	^[GtRrProcessRegistry registerProcess: [] newProcess] value'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> nestedBlockUnregisteredSource [
	^'nestedBlockUnregistered
	^[[] newProcess] value'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> newProcessRegisteredDirectlySource [
	^'newProcessRegisteredDirectly
	^GtRrProcessRegistry registerProcess: [] newProcess'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> newProcessRegisteredViaTemporarySource [
	^'newProcessRegisteredViaTemporary
	| process |
	process := [] newProcess.
	GtRrProcessRegistry registerProcess: process.
	^process'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> newProcessUnregisteredSource [
	^'newProcessUnregistered
	^[] newProcess'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> newProcessWithRegisteredSource [
	^'newProcessWithRegistered
	^GtRrProcessRegistry registerProcess: ([:value | value] newProcessWith: #(1))'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> onForkSource [
	^'onFork
	^[] on: Error fork: [:ex | ex return: nil]'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> packageFindingsAreFromThatPackage [
	"Checking a package covers the methods of its classes on both sides and its extension methods, and answers those that create processes or promises without registering them"
	<gtExample>
	<return: #Array>
	| package methods findings |
	package := self packageOrganizer packageNamed: 'RemoteRunner-MQ'.
	methods := GtRrProcessRegistry methodsOfPackagesNamed: {package name}.
	self assert: (methods anySatisfy: [:each | each methodClass isClassSide]).
	self assert: (methods
				anySatisfy: [:each | each methodClass instanceSide package ~= package]).
	self assert: (methods allSatisfy: [:each | each package = package]).
	findings := GtRrProcessRegistry
				unregisteredProcessCreatorsIn: {package name}.
	self assert: (findings
				allSatisfy: [:each | each class == GtRrUnregisteredProcessCreator]).
	self
		assert: (findings allSatisfy: [:each | methods includes: each method]).
	^findings asArray
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> promiseAssignmentInArgumentSource [
	^'promiseAssignmentInArgument
	| promise |
	GtRrProcessRegistry registerPromise: (promise := [] asAsyncFuture await).
	^promise'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> promiseCascadeOnFutureSource [
	^'promiseCascadeOnFuture
	^GtRrProcessRegistry registerPromise: ([] asAsyncFuture await; yourself)'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> promiseCascadeRegisteredSource [
	^'promiseCascadeRegistered
	^GtRrProcessRegistry registerPromise: ([] asAsyncFuture await then: [:value | value]; yourself)'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> promiseRegisteredViaTemporarySource [
	^'promiseRegisteredViaTemporary
	| promise |
	promise := [] asAsyncFuture await.
	GtRrProcessRegistry registerPromise: promise.
	^promise'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> reassignedTemporaryIsNotDetected [
	"Known limitation: variables are matched by name, regardless of the order of the sends. A process assigned to a temporary that is reassigned before it is registered isn't reported, though the registered process is another one"
	<gtExample>
	<return: #Array>
	| findings |
	findings := GtRrProcessRegistry unregisteredProcessCreatorsInMethodNodes: 
					{RBParser parseMethod: self temporaryReassignedBeforeRegisteringSource}.
	self assert: findings isEmpty.
	^findings asArray
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> registeredPackageNamesIncludeCorePackages [
	<gtExample>
	<return: #Array>
	| names |
	names := GtRrProcessRegistry registeredPackageNames.
	self assert: (names includes: 'RemoteRunner').
	self assert: (names includes: 'RemoteRunner-MQ').
	^names
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> registryHelperSource [
	^'registryHelper
	^GtRrProcessRegistry forkNamed: ''fixture'' do: []'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> remoteRunnerHasNoUnregisteredCreators [
	"Every process and promise created in RemoteRunner is registered in the GtRrProcessRegistry, except in the methods with the <gtRrUnregisteredProcess> pragma"
	<gtExample>
	<return: #Array>
	| findings |
	findings := GtRrProcessRegistry
				unregisteredProcessCreatorsIn: {'RemoteRunner'}.
	self assert: findings isEmpty.
	^findings asArray
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> remoteRunnerMqHasNoUnregisteredCreators [
	"Every process and promise created in RemoteRunner-MQ is registered in the GtRrProcessRegistry"
	<gtExample>
	<return: #Array>
	| findings |
	findings := GtRrProcessRegistry
				unregisteredProcessCreatorsIn: {'RemoteRunner-MQ'}.
	self assert: findings isEmpty.
	^findings asArray
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> temporaryReassignedBeforeRegisteringSource [
	^'temporaryReassignedBeforeRegistering
	| process |
	process := [] newProcess.
	process := Processor activeProcess.
	GtRrProcessRegistry registerProcess: process.
	^process'
]

{ #category : #fixtures }
GtRrProcessRegistryCheckerExamples >> twoProcessesOneRegisteredSource [
	^'twoProcessesOneRegistered
	| registered unregistered |
	registered := [] newProcess.
	unregistered := [] newProcess.
	GtRrProcessRegistry registerProcess: registered.
	^{registered. unregistered}'
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> unknownPackageIsAnError [
	"A misspelt package name signals an error instead of hiding the sites of the package"
	<gtExample>
	<return: #GtRrProcessRegistryCheckerExamples>
	self
		should: 
			[GtRrProcessRegistry unregisteredProcessCreatorsIn: #('NoSuchPackage')]
		raise: Error
		withExceptionDo: 
			[:anError |
			self assert: anError messageText equals: 'Unknown package: NoSuchPackage']
]

{ #category : #examples }
GtRrProcessRegistryCheckerExamples >> unregisteredOfTwoProcessesIsReported [
	"Of two processes created by the same method, only the one that isn't registered is reported"
	<gtExample>
	<return: #GtRrUnregisteredProcessCreator>
	| finding |
	finding := (GtRrProcessRegistry unregisteredProcessCreatorsInMethodNodes: 
					{RBParser parseMethod: self twoProcessesOneRegisteredSource})
				first.
	self assert: finding method isNil.
	self assert: finding nodes size equals: 1.
	self assert: finding nodes first parent isAssignment.
	self assert: finding nodes first parent variable name asString
		equals: 'unregistered'.
	^finding
]
